import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../net/api_client.dart';
import '../util/text.dart';
import 'hls_parser.dart';

/// Fetches an upstream resource. Injectable so tests need no network.
typedef UpstreamOpen = Future<HttpClientResponse> Function(Uri uri, Map<String, String> headers);

/// One playable stream exposed on the loopback server.
class HlsSession {
  HlsSession._(this._proxy, this.id, this._masterUrl, this._localDir)
    : _token = HlsParser.tokenQuery(_masterUrl);

  final HlsProxy _proxy;
  final String id;
  final Directory? _localDir;
  String _masterUrl, _token;
  final _retired = <(String, String)>[];

  String get masterUrl => _masterUrl;

  /// Called when the CDN refuses the address. Resolves to whether [adopt] was
  /// given a new one, in which case the request is repeated.
  Future<bool> Function()? onRefused;

  /// Continues the same video under a newer address. The player keeps the links
  /// it already has; [_current] brings them up to date as they are used.
  void adopt(String url) {
    if (isLocal || url == _masterUrl) return;
    _retired.add((_folder(_masterUrl), _token));
    _masterUrl = url;
    _token = HlsParser.tokenQuery(url);
  }

  static String _folder(String url) {
    final path = url.substringBefore('?');
    return path.substring(0, path.lastIndexOf('/') + 1);
  }

  String _current(String url) {
    for (final (folder, token) in _retired) {
      if (token.isEmpty || !url.contains(token)) continue;
      final fresh = url.replaceFirst(token, _token);
      return fresh.startsWith(folder)
          ? _folder(_masterUrl) + fresh.substring(folder.length)
          : fresh;
    }
    return url;
  }

  bool get isLocal => _localDir != null;

  /// URL for the native player. [maxHeight] 0 keeps adaptive bitrate.
  Uri playbackUri({int maxHeight = 0, String? audioLanguage}) {
    final base = _proxy._base(id);
    if (isLocal) {
      return base.replace(pathSegments: [
        ...base.pathSegments, 'local', p.basename(Uri.parse(masterUrl).toFilePath()),
      ]);
    }
    return base.replace(
      pathSegments: [...base.pathSegments, 'master', 'index.m3u8'],
      queryParameters: {'h': '$maxHeight', 'a': ?audioLanguage},
    );
  }

  Future<HlsMaster> loadMaster() async {
    if (isLocal) {
      return HlsParser.parseMaster(
        await File.fromUri(Uri.parse(masterUrl)).readAsString(), masterUrl, '');
    }
    final (text, url) = await _proxy._fetchText(this, masterUrl);
    return HlsParser.parseMaster(text, url, _token);
  }

  void close() => _proxy._sessions.remove(id);
}

/// Loopback HTTP server between the native player and the CDN.
///
/// Platform players cannot add the CDN's token query to nested playlists and
/// segments, use our DNS-over-HTTPS resolver, or cope with segments served
/// under image/script content types. This rewrites playlists and streams media
/// so they never have to. It binds to 127.0.0.1 only and every path carries a
/// random secret, so other apps on the device cannot use it.
class HlsProxy {
  HlsProxy({UpstreamOpen? open})
    : _open = open ??
          ((uri, headers) => ApiClient.instance.openStream(uri, headers: headers, cdn: true));

  static final instance = HlsProxy();

  final UpstreamOpen _open;
  final _sessions = <String, HlsSession>{};
  final _secret = _randomHex(16);
  Future<HttpServer>? _server;
  int _port = 0;

  static String _randomHex(int bytes) {
    final r = Random.secure();
    return [for (var i = 0; i < bytes; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  Uri _base(String id) => Uri(
    scheme: 'http', host: InternetAddress.loopbackIPv4.address, port: _port,
    pathSegments: [_secret, id],
  );

  /// Opens a session for a remote master URL or a downloaded `file://` one.
  Future<HlsSession> openSession(String masterUrl) async {
    final server = await (_server ??= _start());
    _port = server.port;
    final uri = Uri.parse(masterUrl);
    final session = HlsSession._(
      this, _randomHex(6), masterUrl,
      uri.scheme == 'file' ? File.fromUri(uri).parent : null,
    );
    return _sessions[session.id] = session;
  }

  Future<void> stop() async {
    final server = await _server;
    _server = null;
    _sessions.clear();
    await server?.close(force: true);
  }

  Future<HttpServer> _start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.autoCompress = false;
    server.listen(_handle, onError: (_) {});
    return server;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final parts = req.uri.pathSegments;
      final session = parts.length >= 4 && parts[0] == _secret ? _sessions[parts[1]] : null;
      if (session == null || (req.method != 'GET' && req.method != 'HEAD')) {
        res.statusCode = HttpStatus.notFound;
      } else {
        switch (parts[2]) {
          case 'master':
            await _serveMaster(session, req);
          case 'playlist':
            await _servePlaylist(session, _decode(parts[3]), req);
          case 'media':
            await _serveMedia(session, _decode(parts[3]), req);
          case 'local':
            await _serveLocal(session, parts.skip(3).toList(), req);
          default:
            res.statusCode = HttpStatus.notFound;
        }
      }
    } on HttpStatusException catch (e) {
      _fail(res, e.status);
    } catch (_) {
      _fail(res, HttpStatus.badGateway);
    }
    try {
      await res.close();
    } catch (_) {} // Player hung up mid-segment; normal while seeking.
  }

  static void _fail(HttpResponse res, int status) {
    try {
      res.statusCode = status;
    } catch (_) {} // Headers already sent.
  }

  // Path form is `<base64url(url)>.<ext>`; players sniff the extension.
  static String _encode(String url, String ext) =>
      '${base64Url.encode(utf8.encode(url)).replaceAll('=', '')}$ext';

  static String _decode(String segment) =>
      utf8.decode(base64Url.decode(base64Url.normalize(segment.substringBefore('.'))));

  String _link(HlsSession s, String kind, String url, String ext) =>
      '${_base(s.id)}/$kind/${_encode(url, ext)}';

  static const _refusals = {
    HttpStatus.unauthorized, HttpStatus.forbidden, HttpStatus.gone,
  };

  /// Opens [url] and returns it as it was finally requested. An address that has
  /// expired is renewed once, while the player waits.
  Future<(HttpClientResponse, String)> _request(
    HlsSession s, String url, Map<String, String> headers,
  ) async {
    final used = s.masterUrl;
    var target = s._current(url);
    var res = await _open(Uri.parse(target), headers);
    if (_refusals.contains(res.statusCode) && s.onRefused != null) {
      // Another request may have renewed it in the meantime.
      if (s.masterUrl != used || await s.onRefused!()) {
        await res.drain<void>();
        target = s._current(url);
        res = await _open(Uri.parse(target), headers);
      }
    }
    return (res, target);
  }

  Future<(String, String)> _fetchText(HlsSession s, String requested) async {
    final (res, url) = await _request(s, requested, const {});
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpStatusException(res.statusCode);
    }
    // Relative URIs resolve against the post-redirect address.
    var finalUri = Uri.parse(url);
    for (final r in res.redirects) {
      finalUri = finalUri.resolveUri(r.location);
    }
    final text = await const Utf8Decoder(allowMalformed: true).bind(res).join();
    return (text, finalUri.toString());
  }

  Future<void> _serveMaster(HlsSession s, HttpRequest req) async {
    final (text, url) = await _fetchText(s, s.masterUrl);
    if (!HlsParser.isMaster(text)) {
      return _sendPlaylist(req, _rewriteMedia(s, text, url));
    }
    final height = int.tryParse(req.uri.queryParameters['h'] ?? '') ?? 0;
    final audio = req.uri.queryParameters['a']?.toLowerCase();
    return _sendPlaylist(req, _rewriteMaster(s, text, url, height, audio));
  }

  Future<void> _servePlaylist(HlsSession s, String target, HttpRequest req) async {
    final (text, url) = await _fetchText(s, target);
    return _sendPlaylist(req, _rewriteMedia(s, text, url));
  }

  void _sendPlaylist(HttpRequest req, String body) {
    final bytes = utf8.encode(body);
    req.response
      ..headers.set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl')
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..contentLength = bytes.length;
    if (req.method == 'GET') req.response.add(bytes);
  }

  String _rewriteMaster(HlsSession s, String text, String url, int height, String? audio) {
    // Honour an explicit quality by exposing only that variant; a mere cap
    // would let ABR settle lower.
    final keep = height > 0
        ? HlsParser.parseMaster(text, url, s._token).pick(height)?.uri
        : null;
    final hasAudio = audio != null &&
        HlsParser.parseMaster(text, url, s._token).audio
            .any((a) => a.language?.toLowerCase() == audio);
    final out = <String>[];
    String? pending;
    for (final raw in text.split('\n')) {
      var line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXT-X-STREAM-INF')) {
        pending = line;
      } else if (!line.startsWith('#')) {
        final target = HlsParser.resolve(url, line, s._token);
        if (pending != null && (keep == null || keep == target)) {
          out..add(pending)..add(_link(s, 'playlist', target, '.m3u8'));
        }
        pending = null;
      } else {
        if (line.startsWith('#EXT-X-I-FRAME-STREAM-INF')) continue;
        if (hasAudio && line.startsWith('#EXT-X-MEDIA:') && line.contains('TYPE=AUDIO')) {
          final match = HlsParser.attributes(line)['LANGUAGE']?.toLowerCase() == audio;
          line = line.replaceAll(RegExp(r',(DEFAULT|AUTOSELECT)=(YES|NO)'), '');
          line = '$line,DEFAULT=${match ? 'YES' : 'NO'},AUTOSELECT=YES';
        }
        out.add(_rewriteUriAttribute(line, url, s, 'playlist', (_) => '.m3u8'));
      }
    }
    return '${out.join('\n')}\n';
  }

  String _rewriteMedia(HlsSession s, String text, String url) => [
    for (final raw in text.split('\n'))
      if (raw.trim() case final line when line.isNotEmpty)
        if (line.startsWith('#'))
          _rewriteUriAttribute(line, url, s, 'media', (u) =>
              line.startsWith('#EXT-X-KEY') ? '.bin'
                  : line.startsWith('#EXT-X-MAP') ? '.mp4'
                  : HlsParser.segmentExtension(u))
        else
          _mediaLink(s, HlsParser.resolve(url, line, s._token)),
    '',
  ].join('\n');

  String _mediaLink(HlsSession s, String target) =>
      _link(s, 'media', target, HlsParser.segmentExtension(target));

  String _rewriteUriAttribute(
    String line, String base, HlsSession s, String kind, String Function(String) ext,
  ) => line.replaceFirstMapped(HlsParser.uriAttribute, (m) {
    // DRM / inline keys (data:, skd:) must reach the player untouched.
    if (RegExp(r'^(data|skd):').hasMatch(m[1]!)) return m[0]!;
    final target = HlsParser.resolve(base, m[1]!, s._token);
    return 'URI="${_link(s, kind, target, ext(target))}"';
  });

  static const _contentTypes = {
    '.ts': 'video/mp2t',
    '.m4s': 'video/iso.segment',
    '.mp4': 'video/mp4',
    '.aac': 'audio/aac',
    '.vtt': 'text/vtt',
    '.m3u8': 'application/vnd.apple.mpegurl',
  };

  static void _setType(HttpResponse res, String path) => res.headers.set(
    HttpHeaders.contentTypeHeader,
    _contentTypes[p.extension(path)] ?? 'application/octet-stream',
  );

  Future<void> _serveMedia(HlsSession s, String url, HttpRequest req) async {
    final range = req.headers.value(HttpHeaders.rangeHeader);
    final (upstream, _) = await _request(s, url, {
      HttpHeaders.acceptEncodingHeader: 'identity',
      HttpHeaders.rangeHeader: ?range,
    });
    final res = req.response..statusCode = upstream.statusCode;
    _setType(res, req.uri.path);
    final contentRange = upstream.headers.value(HttpHeaders.contentRangeHeader);
    if (contentRange != null) res.headers.set(HttpHeaders.contentRangeHeader, contentRange);
    if (upstream.contentLength >= 0 &&
        upstream.compressionState != HttpClientResponseCompressionState.decompressed) {
      res.contentLength = upstream.contentLength;
    }
    if (req.method == 'HEAD') {
      await upstream.drain<void>();
    } else {
      await res.addStream(upstream);
    }
  }

  Future<void> _serveLocal(HlsSession s, List<String> parts, HttpRequest req) async {
    final res = req.response;
    final root = s._localDir;
    if (root == null) {
      res.statusCode = HttpStatus.notFound;
      return;
    }
    final file = File(p.normalize(p.joinAll([root.path, ...parts])));
    if (!p.isWithin(root.path, file.path) || !await file.exists()) {
      res.statusCode = HttpStatus.notFound;
      return;
    }
    _setType(res, file.path);
    final length = await file.length();
    var start = 0, end = length;
    final m = RegExp(r'^bytes=(\d+)-(\d*)$')
        .firstMatch(req.headers.value(HttpHeaders.rangeHeader) ?? '');
    if (m != null) {
      start = int.parse(m[1]!);
      if (m[2]!.isNotEmpty) end = min(length, int.parse(m[2]!) + 1);
      if (start >= length || end <= start) {
        res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        return;
      }
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-${end - 1}/$length');
    }
    res.contentLength = end - start;
    if (req.method == 'GET') await res.addStream(file.openRead(start, end));
  }
}
