import 'dart:convert';
import 'dart:io';

import '../store/prefs.dart';
import '../util/json.dart';

class StoredCookie {
  const StoredCookie({
    required this.name,
    required this.value,
    required this.expiresAt,
    required this.domain,
    required this.path,
    required this.secure,
    required this.hostOnly,
  });
  factory StoredCookie.fromJson(Json j) => StoredCookie(
    name: asString(j['name']),
    value: asString(j['value']),
    expiresAt: asInt(j['expiresAt']),
    domain: asString(j['domain']),
    path: asString(j['path'], '/'),
    secure: asBool(j['secure']),
    hostOnly: asBool(j['hostOnly'], true),
  );

  final String name, value, domain, path;
  final int expiresAt;
  final bool secure, hostOnly;

  String get key => '${domain.toLowerCase()}|$path|$name';

  Json toJson() => {
    'name': name, 'value': value, 'expiresAt': expiresAt, 'domain': domain,
    'path': path, 'secure': secure, 'hostOnly': hostOnly,
  };

  bool matches(Uri url) {
    final host = url.host.toLowerCase(), d = domain.toLowerCase();
    if (host != d && (hostOnly || !host.endsWith('.$d'))) return false;
    if (secure && url.scheme != 'https') return false;
    final p = url.path.isEmpty ? '/' : url.path;
    return p == path ||
        (p.startsWith(path) && (path.endsWith('/') || p[path.length] == '/'));
  }

  /// Parses one Set-Cookie header. dart:io's parser throws on values that
  /// real servers send, so this is deliberately lenient.
  static StoredCookie? parse(Uri url, String header, {DateTime? now}) {
    final parts = header.split(';');
    final eq = parts.first.indexOf('=');
    if (eq <= 0) return null;
    final name = parts.first.substring(0, eq).trim();
    var value = parts.first.substring(eq + 1).trim();
    if (value.length > 1 && value.startsWith('"') && value.endsWith('"')) {
      value = value.substring(1, value.length - 1);
    }
    var domain = url.host.toLowerCase();
    var hostOnly = true;
    var secure = false;
    int? expires, maxAge;
    String? path;
    for (final raw in parts.skip(1)) {
      final i = raw.indexOf('=');
      final k = (i < 0 ? raw : raw.substring(0, i)).trim().toLowerCase();
      final v = i < 0 ? '' : raw.substring(i + 1).trim();
      switch (k) {
        case 'domain' when v.isNotEmpty:
          final d = v.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
          // A server may only set cookies for itself or a parent domain.
          if (domain != d && !domain.endsWith('.$d')) return null;
          if (!d.contains('.')) return null;
          domain = d;
          hostOnly = false;
        case 'path' when v.startsWith('/'):
          path = v;
        case 'secure':
          secure = true;
        case 'max-age':
          maxAge = int.tryParse(v);
        case 'expires':
          expires = _parseDate(v);
      }
    }
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return StoredCookie(
      name: name,
      value: value,
      expiresAt: maxAge != null
          ? (maxAge <= 0 ? 0 : nowMs + maxAge * 1000)
          : expires ?? _sessionExpiry,
      domain: domain,
      path: path ?? _defaultPath(url),
      secure: secure,
      hostOnly: hostOnly,
    );
  }

  static const _sessionExpiry = 253402300799999;

  static String _defaultPath(Uri url) {
    final i = url.path.lastIndexOf('/');
    return i <= 0 ? '/' : url.path.substring(0, i);
  }

  static int? _parseDate(String v) {
    try {
      return HttpDate.parse(v.replaceAllMapped(
        RegExp(r'(\d{2})-(\w{3})-(\d{4})'),
        (m) => '${m[1]} ${m[2]} ${m[3]}',
      )).millisecondsSinceEpoch;
    } catch (_) {
      return null;
    }
  }
}

class PersistentCookieJar {
  PersistentCookieJar({this.persist = true});

  static const _prefsKey = 'idlix_cookies';
  static const _nonAuth = {'did', 'cf_clearance', '__cf_bm'};

  final bool persist;
  final _cookies = <String, StoredCookie>{};

  void load() {
    final raw = Prefs.instance.getString(_prefsKey);
    if (raw == null) return;
    try {
      for (final c in asList(jsonDecode(raw), StoredCookie.fromJson)) {
        _cookies[c.key] = c;
      }
      _prune();
    } catch (_) {}
  }

  void saveFromResponse(Uri url, List<String> setCookieHeaders) {
    if (setCookieHeaders.isEmpty) return;
    for (final h in setCookieHeaders) {
      final c = StoredCookie.parse(url, h);
      if (c != null) _cookies[c.key] = c;
    }
    _prune();
    _save();
  }

  List<StoredCookie> cookiesFor(Uri url) {
    _prune();
    return [for (final c in _cookies.values) if (c.matches(url)) c];
  }

  String? headerFor(Uri url) {
    final list = cookiesFor(url);
    return list.isEmpty ? null : list.map((c) => '${c.name}=${c.value}').join('; ');
  }

  void upsert(Uri url, String name, String value) {
    if (name.isEmpty || value.isEmpty) return;
    final c = StoredCookie(
      name: name, value: value, expiresAt: StoredCookie._sessionExpiry,
      domain: url.host, path: '/', secure: url.scheme == 'https', hostOnly: true,
    );
    if (_cookies[c.key]?.value == value) return;
    _cookies[c.key] = c;
    _save();
  }

  void ensure(Uri url, String name, String value) {
    if (!cookiesFor(url).any((c) => c.name == name)) upsert(url, name, value);
  }

  bool hasAuthCookies(Uri url) =>
      cookiesFor(url).any((c) => !_nonAuth.contains(c.name.toLowerCase()));

  void clearAuthCookies() {
    _cookies.removeWhere((_, c) => !_nonAuth.contains(c.name.toLowerCase()));
    _save();
  }

  void _prune() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _cookies.removeWhere((_, c) => c.expiresAt <= now);
  }

  void _save() {
    if (!persist) return;
    Prefs.instance.setString(
      _prefsKey,
      jsonEncode([for (final c in _cookies.values) c.toJson()]),
    );
  }
}
