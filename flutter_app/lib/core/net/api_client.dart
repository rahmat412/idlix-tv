import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import '../models/playback.dart';
import '../store/auth_session_store.dart';
import '../store/prefs.dart';
import '../util/json.dart';
import 'cookie_jar.dart';
import 'dns.dart';

class ApiResponse {
  const ApiResponse(this.status, this.uri, this.body);
  final int status;

  /// Final URL after redirects; reveals which mirror answered.
  final Uri uri;
  final String body;

  bool get ok => status >= 200 && status < 300;

  Json get json {
    final v = asMap(jsonDecode(body));
    if (v == null) throw const FormatException('Expected a JSON object');
    return v;
  }

  ApiError? get error {
    try {
      final v = asMap(jsonDecode(body));
      return v == null ? null : ApiError.fromJson(v);
    } catch (_) {
      return null;
    }
  }

  /// Server-provided message, or [fallback].
  String errorMessage([String? fallback]) {
    final msg = error?.error ?? '';
    return msg.isNotEmpty ? msg : fallback ?? 'HTTP $status';
  }
}

class HttpStatusException implements IOException {
  const HttpStatusException(this.status, [this.context = '']);
  final int status;
  final String context;
  @override
  String toString() => context.isEmpty ? 'HTTP $status' : 'HTTP $status $context';
}

class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const clientVersion = '1.9.0';
  static const _noRefreshPaths = [
    '/api/auth/login', '/api/auth/register', '/api/auth/refresh', '/api/auth/logout',
  ];
  static final _didPattern = RegExp(r'\bdid=([a-fA-F0-9]{20,64})');

  final cookieJar = PersistentCookieJar();
  final dns = DnsResolver();
  String userAgent = 'Idlix-Client/1.0';
  String _deviceProps = '||';
  Future<bool>? _refreshing;

  late final HttpClient http = _newHttpClient();

  HttpClient _newHttpClient() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 30)
    ..idleTimeout = const Duration(seconds: 30)
    ..maxConnectionsPerHost = 12
    ..connectionFactory = (uri, _, _) => connectSecure(uri, () => dns.lookup(uri.host));

  Future<void> init({required String userAgent}) async {
    this.userAgent = userAgent;
    cookieJar.load();
    dns.load();
    AuthSessionStore.instance.load();
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        _deviceProps = '${a.brand}|${a.model}|${a.device}';
      } else if (Platform.isIOS) {
        final i = await info.iosInfo;
        _deviceProps = 'Apple|${i.utsname.machine}|${i.model}';
      } else if (Platform.isMacOS) {
        final m = await info.macOsInfo;
        _deviceProps = 'Apple|${m.model}|${m.arch}';
      } else if (Platform.isWindows) {
        _deviceProps = 'Microsoft|PC|Windows';
      } else if (Platform.isLinux) {
        _deviceProps = 'Linux|PC|Linux';
      }
    } catch (_) {}
  }

  String get deviceId => _persisted('device_session_id', () => _hex());

  set deviceId(String value) {
    if (value.trim().isNotEmpty) {
      Prefs.instance.setString('device_session_id', value.trim());
    }
  }

  String get _refreshRecovery =>
      _persisted('auth_refresh_recovery', () => _hex() + _hex().substring(0, 16));

  String get fingerprint => sha256.convert(utf8.encode('$deviceId|$_deviceProps')).toString();

  static String _hex() => const Uuid().v4().replaceAll('-', '');

  static String _persisted(String key, String Function() create) {
    final saved = Prefs.instance.getString(key);
    if (saved != null && saved.isNotEmpty) return saved;
    final value = create();
    Prefs.instance.setString(key, value);
    return value;
  }

  Uri url(String path, [Map<String, Object?> query = const {}]) {
    final q = {
      for (final e in query.entries)
        if (e.value != null) e.key: '${e.value}',
    };
    return AppConfig.backendUri.replace(path: path, queryParameters: q.isEmpty ? null : q);
  }

  Future<ApiResponse> get(Uri uri, {Map<String, String> headers = const {}}) =>
      _call('GET', uri, headers: headers);

  Future<ApiResponse> post(Uri uri, Json body, {Map<String, String> headers = const {}}) =>
      _call('POST', uri, body: body, headers: headers);

  Future<ApiResponse> patch(Uri uri, Json body) => _call('PATCH', uri, body: body);

  Future<ApiResponse> delete(Uri uri, [Json? body]) => _call('DELETE', uri, body: body);

  Future<ApiResponse> _call(
    String method,
    Uri uri, {
    Json? body,
    Map<String, String> headers = const {},
  }) async {
    final res = await _exchange(method, uri, body: body, headers: headers);
    if (res.status != 401 || _noRefreshPaths.any(uri.path.endsWith)) return res;
    if (!cookieJar.hasAuthCookies(uri) && !AuthSessionStore.instance.isAuthenticated) {
      return res;
    }
    // Every concurrent 401 waits on the same refresh.
    final refreshed = await (_refreshing ??=
        _refresh(uri).whenComplete(() => _refreshing = null));
    return refreshed ? _exchange(method, uri, body: body, headers: headers) : res;
  }

  Future<bool> _refresh(Uri failed) async {
    try {
      final res = await _exchange(
        'POST',
        Uri.parse('${failed.origin}/api/auth/refresh?bootstrap=0'),
        body: const {},
        headers: {'X-Refresh-Recovery': _refreshRecovery},
      );
      if (res.ok) return true;
      if (res.status == 409 && res.error?.code == 'REFRESH_RACE') {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        final me = await _exchange('GET', Uri.parse('${failed.origin}/api/auth/me'));
        if (me.ok) return true;
      }
      if (res.status == 401) {
        cookieJar.clearAuthCookies();
        AuthSessionStore.instance.setGuest();
      }
    } catch (_) {}
    return false;
  }

  Future<ApiResponse> _exchange(
    String method,
    Uri uri, {
    Json? body,
    Map<String, String> headers = const {},
  }) async {
    Future<ApiResponse> run() async {
      var currentMethod = method;
      var current = uri;
      for (var hop = 0; hop < 10; hop++) {
        final req = await http.openUrl(currentMethod, current);
        req.followRedirects = false;
        _applyHeaders(req, current, headers);
        if (currentMethod == 'POST' ||
            currentMethod == 'PATCH' ||
            (currentMethod == 'DELETE' && body != null)) {
          final bytes = utf8.encode(jsonEncode(body ?? const {}));
          req.headers.contentType = ContentType.json;
          req.contentLength = bytes.length;
          req.add(bytes);
        }
        final res = await req.close();
        _storeCookies(current, res);
        final location = res.headers.value(HttpHeaders.locationHeader);
        if (location != null && const {301, 302, 303, 307, 308}.contains(res.statusCode)) {
          await res.drain<void>();
          final next = current.resolve(location);
          if (current.scheme == 'https' && next.scheme != 'https') {
            throw const HttpException('Refusing HTTPS to HTTP redirect');
          }
          // Never replay a request body (credentials, claims) on a foreign site.
          final keepsMethod = const {307, 308}.contains(res.statusCode);
          if (keepsMethod && currentMethod != 'GET' && !_sameSite(current, next)) {
            throw HttpException('Refusing cross-site $currentMethod redirect');
          }
          // As a GET it would succeed without having changed anything.
          if (!keepsMethod && (currentMethod == 'PATCH' || currentMethod == 'DELETE')) {
            throw HttpException('Refusing to turn $currentMethod into GET');
          }
          if (!keepsMethod && currentMethod != 'HEAD') currentMethod = 'GET';
          current = next;
          continue;
        }
        final text = await utf8.decoder.bind(res).join();
        return ApiResponse(res.statusCode, current, text);
      }
      throw const HttpException('Too many redirects');
    }

    return run().timeout(const Duration(seconds: 60));
  }

  static bool _sameSite(Uri a, Uri b) =>
      a.host == b.host || (AppConfig.isBackendHost(a.host) && AppConfig.isBackendHost(b.host));

  void _applyHeaders(HttpClientRequest req, Uri uri, Map<String, String> extra) {
    final h = req.headers;
    h.set(HttpHeaders.acceptHeader, 'application/json, text/plain, */*');
    h.set(HttpHeaders.userAgentHeader, userAgent);
    h.set(HttpHeaders.refererHeader, '${uri.origin}/');
    h.set('Origin', uri.origin);
    if (uri.path.contains('/api/auth/')) h.set('X-Client-Version', clientVersion);
    if (uri.path.endsWith('/api/auth/login')) h.set('X-Client-Fp', fingerprint);
    extra.forEach(h.set);
    if (AppConfig.isBackendHost(uri.host)) cookieJar.ensure(uri, 'did', deviceId);
    final cookie = cookieJar.headerFor(uri);
    if (cookie != null) h.set(HttpHeaders.cookieHeader, cookie);
  }

  void _storeCookies(Uri uri, HttpClientResponse res) {
    final setCookies = res.headers[HttpHeaders.setCookieHeader];
    if (setCookies == null) return;
    cookieJar.saveFromResponse(uri, setCookies);
    for (final c in setCookies) {
      final did = _didPattern.firstMatch(c)?.group(1);
      if (did != null) {
        deviceId = did;
        cookieJar.upsert(uri, 'did', did);
      }
    }
  }

  Future<WebSocket> openSocket(String path, {required String protocol}) {
    final page = url(path);
    return WebSocket.connect(
      '${page.replace(scheme: page.scheme == 'https' ? 'wss' : 'ws')}',
      protocols: [protocol],
      headers: {
        HttpHeaders.userAgentHeader: userAgent,
        'Origin': page.origin,
        HttpHeaders.cookieHeader: ?cookieJar.headerFor(page),
      },
      customClient: http,
    ).timeout(const Duration(seconds: 20));
  }

  /// Opens a cookie-less streaming GET, used for CDN media, zips and APKs.
  Future<HttpClientResponse> openStream(
    Uri uri, {
    Map<String, String> headers = const {},
    bool cdn = false,
  }) async {
    final req = await http.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, cdn ? AppConfig.cdnUserAgent : userAgent);
    if (cdn) {
      req.headers.set(HttpHeaders.refererHeader, '${AppConfig.origin}/');
      req.headers.set('Origin', AppConfig.origin);
    }
    headers.forEach(req.headers.set);
    return req.close();
  }

  Future<Uint8List> fetchBytes(
    Uri uri, {
    bool cdn = false,
    int maxBytes = 32 * 1024 * 1024,
  }) async {
    Future<Uint8List> run() async {
      final res = await openStream(uri, cdn: cdn);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        await res.drain<void>();
        throw HttpStatusException(res.statusCode);
      }
      final out = BytesBuilder(copy: false);
      await for (final chunk in res) {
        out.add(chunk);
        if (out.length > maxBytes) throw const HttpException('Response too large');
      }
      return out.takeBytes();
    }

    return run().timeout(const Duration(seconds: 60));
  }

  Future<String> fetchText(Uri uri, {bool cdn = false}) async =>
      utf8.decode(await fetchBytes(uri, cdn: cdn, maxBytes: 8 << 20), allowMalformed: true);
}
