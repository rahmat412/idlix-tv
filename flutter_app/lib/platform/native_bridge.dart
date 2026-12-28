import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum MediaAction { play, pause, next, previous, seek }

typedef DownloadAction = ({String action, String contentId});

/// Platform features Flutter has no API for. Everything degrades to a no-op
/// where the host does not implement it (iOS, tests).
class NativeBridge {
  NativeBridge._() {
    _channel.setMethodCallHandler(_onCall);
  }
  static final instance = NativeBridge._();
  static const _channel = MethodChannel('idlix/native');

  final inPip = ValueNotifier(false);
  final _media = StreamController<(MediaAction, int)>.broadcast();
  final _downloads = StreamController<DownloadAction>.broadcast();

  /// Notification / headset / lock-screen controls; the int is a seek target.
  Stream<(MediaAction, int)> get mediaActions => _media.stream;
  Stream<DownloadAction> get downloadActions => _downloads.stream;

  bool get supportsPip => Platform.isAndroid;

  Future<Object?> _onCall(MethodCall call) async {
    final args = call.arguments;
    switch (call.method) {
      case 'pipChanged':
        inPip.value = args as bool;
      case 'mediaAction':
        final map = (args as Map).cast<String, Object?>();
        final action = MediaAction.values.asNameMap()[map['action']];
        if (action != null) _media.add((action, (map['positionMs'] as int?) ?? 0));
      case 'downloadAction':
        final map = (args as Map).cast<String, String>();
        _downloads.add((action: map['action']!, contentId: map['contentId']!));
    }
    return null;
  }

  Future<T?> _invoke<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('NativeBridge.$method failed: ${e.message}');
      return null;
    }
  }

  Future<bool> enterPip() async => await _invoke<bool>('enterPip') ?? false;

  /// While active, leaving the app enters picture-in-picture.
  Future<void> setPipEligible(bool eligible) => _invoke('setPipEligible', eligible);

  Future<double?> getVolume() => _invoke<double>('getVolume');
  Future<void> setVolume(double v) => _invoke('setVolume', v);

  /// Android only; false when the device refused.
  Future<bool> setVolumeBoost(int playerId, int percent) async =>
      await _invoke<bool>('setVolumeBoost', {'playerId': playerId, 'percent': percent}) ?? false;

  Future<double?> getBrightness() => _invoke<double>('getBrightness');

  /// Null restores the system brightness.
  Future<void> setBrightness(double? v) => _invoke('setBrightness', v);

  /// Null clears the preference.
  Future<void> setRefreshRate(double? fps) => _invoke('setRefreshRate', fps);
  Future<List<double>> supportedRefreshRates() async =>
      (await _invoke<List<Object?>>('supportedRefreshRates'))?.cast<double>() ?? const [];

  Future<void> updatePlayback({
    required String title,
    required bool playing,
    required int positionMs,
    required int durationMs,
    required double speed,
    required bool hasNext,
  }) => _invoke('updatePlayback', {
    'title': title, 'playing': playing, 'positionMs': positionMs,
    'durationMs': durationMs, 'speed': speed, 'hasNext': hasNext,
  });
  Future<void> stopPlayback() => _invoke('stopPlayback');

  Future<void> updateDownloads({
    required String contentId,
    required String title,
    required String text,
    required int percent,
    required bool indeterminate,
    required String pauseLabel,
    required String cancelLabel,
  }) => _invoke('updateDownloads', {
    'contentId': contentId, 'title': title, 'text': text, 'percent': percent,
    'indeterminate': indeterminate, 'pauseLabel': pauseLabel, 'cancelLabel': cancelLabel,
  });
  Future<void> stopDownloads() => _invoke('stopDownloads');
  Future<void> requestNotificationPermission() => _invoke('requestNotificationPermission');

  Future<bool> isValidApk(String path) async => await _invoke<bool>('isValidApk', path) ?? false;

  /// Opens the system installer, or the "unknown sources" screen first.
  Future<bool> installApk(String path) async => await _invoke<bool>('installApk', path) ?? false;
}
