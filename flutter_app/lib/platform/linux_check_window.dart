import 'package:flutter/services.dart';

/// The small window that shows the security check on Linux; see
/// `linux/runner/check_window.cc`. One at a time.
abstract final class LinuxCheckWindow {
  static const _channel = MethodChannel('idlix/check_window');

  static Future<void> open({
    required String title,
    required String html,
    required Uri baseUrl,
    required String deviceId,
    required void Function(String message) onMessage,
    required void Function() onClosed,
  }) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'message':
          onMessage(call.arguments as String);
        case 'closed':
          onClosed();
      }
    });
    return _channel.invokeMethod('open', {
      'title': title, 'html': html, 'baseUrl': '$baseUrl',
      'host': baseUrl.host, 'deviceId': deviceId,
    });
  }

  static Future<void> close() {
    _channel.setMethodCallHandler(null);
    return _channel.invokeMethod('close');
  }
}
