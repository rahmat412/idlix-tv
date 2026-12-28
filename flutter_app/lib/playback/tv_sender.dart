import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/store/prefs.dart';

enum TvSendResult { sent, wrongCode, unreachable, refused }

/// Hands the address of a playing video to the Samsung TV app, which shows its
/// own address and a six-digit code while it waits. The TV then streams by
/// itself; nothing more goes through the phone.
abstract final class TvSender {
  static const defaultPort = 8130;
  static const _addressKey = 'tv_address';

  static String get lastAddress => Prefs.instance.getString(_addressKey) ?? '';

  /// Reads `192.168.1.20` or `192.168.1.20:8130`. Home network addresses only,
  /// so a typo cannot send the video address out to the internet. Some number
  /// pads offer a comma instead of a dot.
  static ({String host, int port})? parseAddress(String raw) {
    final m = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{1,5}))?$').firstMatch(raw.trim().replaceAll(',', '.'));
    if (m == null) return null;
    final octets = m[1]!.split('.').map(int.parse).toList();
    final port = m[2] == null ? defaultPort : int.parse(m[2]!);
    if (octets.any((o) => o > 255) || port < 1 || port > 65535) return null;
    final [a, b, ...] = octets;
    final home = a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
    return home ? (host: octets.join('.'), port: port) : null;
  }

  static bool isCode(String raw) => RegExp(r'^\d{6}$').hasMatch(raw.trim());

  /// Only a stream from the internet can be sent, not a downloaded copy.
  static bool canSend(String? url) => url != null && url.startsWith('https://');

  static Future<TvSendResult> send({
    required String address,
    required String code,
    required String url,
    required String title,
  }) async {
    final target = parseAddress(address);
    if (target == null) return TvSendResult.unreachable;
    final result = await post(
      Uri(scheme: 'http', host: target.host, port: target.port, path: '/cast'),
      code: code.trim(), url: url, title: title,
    );
    if (result == TvSendResult.sent) await Prefs.instance.setString(_addressKey, address.trim());
    return result;
  }

  static Future<TvSendResult> post(
    Uri endpoint, {
    required String code,
    required String url,
    required String title,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    // The home network is reached directly, never through a proxy.
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..findProxy = (_) => 'DIRECT';
    try {
      return await () async {
        final body = utf8.encode(jsonEncode({'code': code, 'url': url, 'title': title}));
        final req = await client.postUrl(endpoint);
        req
          ..followRedirects = false
          ..headers.contentType = ContentType.json
          ..contentLength = body.length
          ..add(body);
        final res = await req.close();
        await res.drain<void>();
        return switch (res.statusCode) {
          200 => TvSendResult.sent,
          403 => TvSendResult.wrongCode,
          _ => TvSendResult.refused,
        };
      }().timeout(timeout);
    } on IOException {
      return TvSendResult.unreachable;
    } on TimeoutException {
      return TvSendResult.unreachable;
    } finally {
      client.close(force: true);
    }
  }
}
