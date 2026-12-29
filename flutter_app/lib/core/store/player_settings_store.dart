import 'package:flutter/foundation.dart';

import '../player/player_helpers.dart';
import '../util/text.dart';
import 'prefs.dart';

class PlayerSettingsStore extends ChangeNotifier {
  PlayerSettingsStore._();
  static final instance = PlayerSettingsStore._();

  static const qualityAuto = 0;
  static const autoHideOptionsMs = [3000, 5000, 8000];
  static const doubleTapOptionsSec = [5, 10, 15, 30];
  static const volumeBoostOptions = [100, 150, 200, 300];

  double playbackSpeed = PlaybackSpeed.normal;
  int qualityHeight = qualityAuto;
  String? audioLanguage;
  int autoHideDelayMs = 5000;
  int doubleTapIntervalSec = 10;

  /// In percent of the video's own level.
  int volumeBoost = 100;

  /// The app's own volume on a computer, from 0 to 1.
  double volume = 1;
  bool backgroundPlayEnabled = true;
  bool pipButtonEnabled = true;
  bool matchRefreshRate = true;

  void load() {
    final p = Prefs.instance;
    playbackSpeed = PlaybackSpeed.clamp(p.getDouble('playback_speed') ?? PlaybackSpeed.normal);
    qualityHeight = _atLeastZero(p.getInt('quality_height') ?? qualityAuto);
    audioLanguage = p.getString('audio_language').orNull;
    autoHideDelayMs = snap(p.getInt('auto_hide_delay_ms') ?? 5000, autoHideOptionsMs);
    doubleTapIntervalSec = snap(p.getInt('double_tap_interval_sec') ?? 10, doubleTapOptionsSec);
    volumeBoost = snap(p.getInt('volume_boost') ?? 100, volumeBoostOptions);
    volume = (p.getDouble('player_volume') ?? 1).clamp(0, 1);
    backgroundPlayEnabled = p.getBool('background_play_enabled') ?? true;
    pipButtonEnabled = p.getBool('pip_button_enabled') ?? true;
    matchRefreshRate = p.getBool('match_refresh_rate') ?? true;
    notifyListeners();
  }

  static int _atLeastZero(int v) => v < 0 ? 0 : v;

  /// Nearest allowed option; ties go to the smaller one.
  static int snap(int value, List<int> options) =>
      options.reduce((a, b) => (a - value).abs() <= (b - value).abs() ? a : b);

  void setPlaybackSpeed(double v) {
    playbackSpeed = PlaybackSpeed.clamp(v);
    Prefs.instance.setDouble('playback_speed', playbackSpeed);
    notifyListeners();
  }

  void setQualityHeight(int v) {
    qualityHeight = _atLeastZero(v);
    Prefs.instance.setInt('quality_height', qualityHeight);
    notifyListeners();
  }

  void setAudioLanguage(String? v) {
    audioLanguage = v?.trim().orNull;
    audioLanguage == null
        ? Prefs.instance.remove('audio_language')
        : Prefs.instance.setString('audio_language', audioLanguage!);
    notifyListeners();
  }

  void setAutoHideDelayMs(int v) {
    autoHideDelayMs = snap(v, autoHideOptionsMs);
    Prefs.instance.setInt('auto_hide_delay_ms', autoHideDelayMs);
    notifyListeners();
  }

  void setDoubleTapIntervalSec(int v) {
    doubleTapIntervalSec = snap(v, doubleTapOptionsSec);
    Prefs.instance.setInt('double_tap_interval_sec', doubleTapIntervalSec);
    notifyListeners();
  }

  void setVolumeBoost(int v) {
    volumeBoost = snap(v, volumeBoostOptions);
    Prefs.instance.setInt('volume_boost', volumeBoost);
    notifyListeners();
  }

  void setVolume(double v) {
    volume = v.clamp(0, 1);
    Prefs.instance.setDouble('player_volume', volume);
    notifyListeners();
  }

  void setBackgroundPlayEnabled(bool v) {
    backgroundPlayEnabled = v;
    Prefs.instance.setBool('background_play_enabled', v);
    notifyListeners();
  }

  void setPipButtonEnabled(bool v) {
    pipButtonEnabled = v;
    Prefs.instance.setBool('pip_button_enabled', v);
    notifyListeners();
  }

  void setMatchRefreshRate(bool v) {
    matchRefreshRate = v;
    Prefs.instance.setBool('match_refresh_rate', v);
    notifyListeners();
  }
}
