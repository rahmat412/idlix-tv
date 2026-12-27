import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../store/prefs.dart';

enum DnsProvider {
  google('google', 'dns.google', ['8.8.8.8', '8.8.4.4']),
  cloudflare('cloudflare', 'cloudflare-dns.com', ['1.1.1.1', '1.0.0.1']),
  adguard('adguard', 'dns.adguard-dns.com', ['94.140.14.14', '94.140.15.15']),
  system('system', '', []);

  const DnsProvider(this.key, this.host, this.bootstrapIps);
  final String key, host;
  final List<String> bootstrapIps;

  static DnsProvider fromKey(String? key) =>
      values.firstWhere((p) => p.key == key, orElse: () => google);
}

/// Minimal RFC 1035 codec: just enough for DoH A-record queries.
abstract final class DnsMessage {
  static Uint8List encodeQuery(String host) {
    final b = BytesBuilder();
    b.add([0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0]); // id 0, RD, one question
    for (final label in host.split('.')) {
      final bytes = ascii.encode(label);
      if (bytes.isEmpty || bytes.length > 63) {
        throw FormatException('Invalid host name', host);
      }
      b.addByte(bytes.length);
      b.add(bytes);
    }
    b.add([0, 0, 1, 0, 1]); // root, type A, class IN
    return b.toBytes();
  }

  static List<InternetAddress> decodeAddresses(Uint8List data) {
    if (data.length < 12) return const [];
    final view = ByteData.sublistView(data);
    if (data[3] & 0x0F != 0) return const []; // RCODE
    final questions = view.getUint16(4), answers = view.getUint16(6);
    var pos = 12;
    final out = <InternetAddress>[];
    try {
      for (var i = 0; i < questions; i++) {
        pos = _skipName(data, pos) + 4;
      }
      for (var i = 0; i < answers; i++) {
        pos = _skipName(data, pos);
        final type = view.getUint16(pos);
        final length = view.getUint16(pos + 8);
        pos += 10;
        if (type == 1 && length == 4) {
          out.add(InternetAddress.fromRawAddress(
            Uint8List.fromList(data.sublist(pos, pos + 4)),
          ));
        }
        pos += length;
      }
    } on RangeError {
      return out;
    }
    return out;
  }

  static int _skipName(Uint8List data, int pos) {
    while (true) {
      final len = data[pos];
      if (len == 0) return pos + 1;
      if (len & 0xC0 == 0xC0) return pos + 2; // compression pointer
      pos += len + 1;
    }
  }
}

typedef DohLookup = Future<List<InternetAddress>> Function(DnsProvider provider, String host);
typedef SystemLookup = Future<List<InternetAddress>> Function(String host);

/// DNS-over-HTTPS with an in-memory cache. After two consecutive DoH failures
/// it falls back to system DNS for two minutes.
class DnsResolver {
  DnsResolver({DohLookup? doh, SystemLookup? system, DateTime Function()? clock})
    : _doh = doh ?? _queryDoh,
      _system = system ?? InternetAddress.lookup,
      _now = clock ?? DateTime.now;

  static const _prefsKey = 'custom_doh_provider';
  static const _ttl = Duration(minutes: 10);
  static const _cooldown = Duration(minutes: 2);

  final DohLookup _doh;
  final SystemLookup _system;
  final DateTime Function() _now;
  final _cache = <String, (List<InternetAddress>, DateTime)>{};
  int _failures = 0;
  DateTime? _trippedUntil;
  DnsProvider provider = DnsProvider.google;

  void load() => provider = DnsProvider.fromKey(Prefs.instance.getString(_prefsKey));

  void setProvider(DnsProvider p) {
    provider = p;
    Prefs.instance.setString(_prefsKey, p.key);
    _cache.clear();
    _failures = 0;
    _trippedUntil = null;
  }

  Future<List<InternetAddress>> lookup(String host) async {
    final literal = InternetAddress.tryParse(host);
    if (literal != null) return [literal];
    if (host == 'localhost') return [InternetAddress.loopbackIPv4];

    final now = _now();
    final cached = _cache[host];
    if (cached != null && now.isBefore(cached.$2)) return cached.$1;

    final tripped = _trippedUntil != null && now.isBefore(_trippedUntil!);
    if (provider != DnsProvider.system && !tripped) {
      try {
        final result = await _doh(provider, host);
        if (result.isNotEmpty) {
          _failures = 0;
          return _remember(host, result);
        }
      } catch (_) {
        if (++_failures >= 2) _trippedUntil = _now().add(_cooldown);
      }
    }
    return _remember(host, await _system(host));
  }

  List<InternetAddress> _remember(String host, List<InternetAddress> list) {
    final sorted = [
      ...list.where((a) => a.type == InternetAddressType.IPv4),
      ...list.where((a) => a.type != InternetAddressType.IPv4),
    ];
    _cache[host] = (sorted, _now().add(_ttl));
    return sorted;
  }

  /// Bypasses the cache; used by the settings "test" button.
  Future<({int ms, String ip})> test(DnsProvider p, String host) async {
    final sw = Stopwatch()..start();
    final result = p == DnsProvider.system ? await _system(host) : await _doh(p, host);
    if (result.isEmpty) throw const SocketException('No IP address returned');
    return (ms: sw.elapsedMilliseconds, ip: result.first.address);
  }

  static final _dohClient = HttpClient()
    ..connectionTimeout = const Duration(milliseconds: 2500)
    ..connectionFactory = (uri, _, _) => connectSecure(
      uri,
      () async => [
        for (final p in DnsProvider.values)
          if (p.host == uri.host)
            for (final ip in p.bootstrapIps) InternetAddress(ip),
      ],
    );

  static Future<List<InternetAddress>> _queryDoh(DnsProvider p, String host) {
    Future<List<InternetAddress>> run() async {
      final query = base64Url.encode(DnsMessage.encodeQuery(host)).replaceAll('=', '');
      final req = await _dohClient.getUrl(Uri.https(p.host, '/dns-query', {'dns': query}));
      req.headers.set(HttpHeaders.acceptHeader, 'application/dns-message');
      final res = await req.close();
      final body = await res.fold(BytesBuilder(), (b, chunk) => b..add(chunk));
      if (res.statusCode != 200) throw HttpException('DoH HTTP ${res.statusCode}');
      return DnsMessage.decodeAddresses(body.toBytes());
    }

    return run().timeout(const Duration(seconds: 3));
  }
}

/// Opens a TCP/TLS connection to the first reachable address while keeping the
/// original host name for SNI and certificate validation.
Future<ConnectionTask<Socket>> connectSecure(
  Uri uri,
  Future<List<InternetAddress>> Function() resolve,
) async {
  var cancelled = false;
  Socket? current;

  Future<Socket> connect() async {
    Object? lastError;
    for (final address in await resolve()) {
      if (cancelled) break;
      try {
        final socket = await Socket.connect(
          address,
          uri.port,
          timeout: const Duration(seconds: 10),
        );
        current = socket;
        if (cancelled) {
          socket.destroy();
          break;
        }
        if (uri.scheme != 'https') return socket;
        return current = await SecureSocket.secure(socket, host: uri.host);
      } catch (e) {
        lastError = e;
      }
    }
    if (lastError != null) throw lastError;
    throw SocketException('No reachable address for ${uri.host}');
  }

  return ConnectionTask.fromSocket(connect(), () {
    cancelled = true;
    current?.destroy();
  });
}
