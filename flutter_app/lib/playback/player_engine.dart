import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/hls/hls_parser.dart';
import '../core/hls/hls_proxy.dart';
import '../core/models/playback.dart';
import '../core/player/player_helpers.dart';
import '../core/player/subtitles.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/store/player_settings_store.dart';
import '../core/store/watch_history_store.dart';
import '../l10n/strings.dart';
import '../platform/native_bridge.dart';
import 'playback_session.dart';
import 'volume_boost.dart';

/// Plays whatever [session] resolves. Structural changes go through
/// [notifyListeners]; the clock has its own notifier so that a tick only
/// rebuilds what shows the time.
class PlayerEngine extends ChangeNotifier with WidgetsBindingObserver {
  PlayerEngine(this.session, {this.isTv = false, this.together = false}) {
    // The TV app has no background playback and starts every title at 1x.
    speed = isTv || together ? PlaybackSpeed.normal : _settings.playbackSpeed;
    WidgetsBinding.instance.addObserver(this);
    session.addListener(_sync);
    _mediaSub = _native.mediaActions.listen(_onMediaAction);
    _native.inPip.addListener(notifyListeners);
    _sync();
  }

  final PlaybackSession session;
  final bool isTv;

  /// Others watch the same at the same time.
  final bool together;

  /// Someone else decides what plays and where.
  bool get guided => _guided;
  bool _guided = false;
  set guided(bool value) {
    if (value == _guided) return;
    _guided = value;
    notifyListeners();
  }

  final _settings = PlayerSettingsStore.instance;
  final _native = NativeBridge.instance;
  late final StreamSubscription<(MediaAction, int)> _mediaSub;

  static const _saveEveryMs = 5000;
  static const _nextCardMs = 90000;

  // The CDN refuses an address after an hour. It is replaced with time to spare,
  // since the viewer may have to complete a check for the new one.
  static const _renewAfter = Duration(minutes: 50);
  static const _renewRetry = Duration(minutes: 3);

  final position = ValueNotifier<int>(0);
  VideoPlayerController? controller;
  HlsSession? _hls;
  HlsMaster? master;
  late double speed;
  bool muted = false;

  /// The device refused the chosen volume boost.
  bool boostFailed = false;

  /// Set by the UI when it wants the display to match the video.
  bool _fullscreen = false;

  /// [PlaybackSession.streamId] of what is open; 0 is nothing.
  int _openedId = 0;
  DateTime? _renewTriedAt;

  /// Belongs to [controller]; the session may already have moved on.
  PlaybackTarget? _openedTarget;
  ResolvedPlayback? _openedStream;
  ProgressReporter? _reporter;
  SubtitleTrack? _loadedSubtitle;
  CueTimeline cues = CueTimeline(const []);
  int _generation = 0;
  int _lastSavedMs = 0;
  bool _ended = false;
  bool _resumeOnForeground = false;
  bool _disposed = false;
  ({bool playing, bool buffering, bool ready, int duration})? _lastShape;

  VideoPlayerValue? get _value => controller?.value;
  bool get isReady => _value?.isInitialized ?? false;
  bool get isPlaying => _value?.isPlaying ?? false;
  bool get isBuffering => session.stream != null && (!isReady || _value!.isBuffering);
  int get durationMs => _value?.duration.inMilliseconds ?? 0;
  int get bufferedMs {
    final ranges = _value?.buffered ?? const [];
    return ranges.isEmpty ? 0 : ranges.last.end.inMilliseconds;
  }

  double get videoAspect {
    final a = _value?.aspectRatio ?? 0;
    return a > 0 && a != 1.0 ? a : 16 / 9;
  }

  List<HlsQuality> get qualities => master?.qualities ?? const [];
  List<HlsAudio> get audioTracks => master?.audio ?? const [];
  HlsVariant? get currentVariant => master?.pick(_settings.qualityHeight);

  bool get showNextCard {
    final left = durationMs - position.value;
    return !together &&
        session.next != null &&
        !session.nextDismissed &&
        durationMs > 60000 &&
        left <= _nextCardMs;
  }

  int get nextInSeconds => ((durationMs - position.value) / 1000).ceil().clamp(0, 90);

  // Loading ----------------------------------------------------------------

  void _sync() {
    if (_disposed) return;
    final stream = session.stream;
    final id = stream == null ? 0 : session.streamId;
    if (id != _openedId) {
      _openedId = id;
      _renewTriedAt = null;
      if (stream == null) {
        unawaited(_close());
      } else {
        unawaited(_open(stream, session.startPositionMs));
      }
    } else if (_openedStream != null) {
      _openedStream = stream; // It may have a newer address and token.
    }
    _syncSubtitle(stream);
    notifyListeners();
  }

  void _syncSubtitle(ResolvedPlayback? stream) {
    final track = stream == null ? null : session.activeSubtitle;
    if (track == _loadedSubtitle) return;
    _loadedSubtitle = track;
    cues = CueTimeline(const []);
    if (track == null) return;
    SubtitleParser.load(track, stream!.hlsMasterUrl).then((list) {
      if (_disposed || _loadedSubtitle != track) return;
      cues = CueTimeline(list);
      notifyListeners();
    }, onError: (Object e) => debugPrint('Subtitle failed to load: $e'));
  }

  Future<void> _close() async {
    _generation++;
    saveProgress();
    _report();
    _reporter?.close();
    _reporter = null;
    final c = controller;
    controller = null;
    _openedTarget = null;
    _openedStream = null;
    c?.removeListener(_onValue);
    _hls?.close();
    _hls = null;
    master = null;
    position.value = 0;
    _lastShape = null;
    unawaited(WakelockPlus.disable().catchError((_) {}));
    if (!isTv) {
      unawaited(_native.stopPlayback());
      unawaited(_native.setPipEligible(false));
    }
    await c?.dispose();
  }

  Future<void> _open(ResolvedPlayback stream, int startMs, {bool play = true}) async {
    final id = _openedId;
    await _close();
    if (_disposed || _openedId != id) return;
    final generation = ++_generation;
    _ended = false;
    final target = _openedTarget = session.target;
    _openedStream = stream;
    _reporter = target == null
        ? null
        : WatchHistorySync.instance.reporter(target.contentType, target.contentId, startMs);
    _lastSavedMs = startMs;
    position.value = startMs;
    try {
      final hls = _hls = await HlsProxy.instance.openSession(stream.hlsMasterUrl);
      if (generation != _generation) return hls.close();
      hls.onRefused = _renew;
      unawaited(hls.loadMaster().then((m) {
        if (generation != _generation) return;
        master = m;
        notifyListeners();
        _applyRefreshRate();
      }, onError: (Object e) => debugPrint('Master playlist unavailable: $e')));
      await _attach(generation, hls, startMs, play);
    } catch (e) {
      debugPrint('Playback failed: $e');
      if (generation == _generation) session.playbackFailed(S.current.loadingError);
    }
  }

  Future<void> _attach(int generation, HlsSession hls, int startMs, bool play) async {
    VolumeBoost.choosePlayer(_settings.volumeBoost);
    final c = VideoPlayerController.networkUrl(
      hls.playbackUri(maxHeight: _settings.qualityHeight, audioLanguage: _settings.audioLanguage),
      formatHint: VideoFormat.hls,
      // Pausing in the background is decided here, not by the plugin.
      videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
    );
    controller = c;
    notifyListeners();
    try {
      await c.initialize();
      if (generation != _generation) return;
      if (startMs > 0) await c.seekTo(Duration(milliseconds: startMs));
      await _applyVolume();
      if (generation != _generation) return;
      c.addListener(_onValue);
      if (play) await c.play();
      await _applySpeed();
      _onValue();
    } catch (_) {
      // Errors of a player that was already replaced don't matter.
      if (generation == _generation) rethrow;
    }
  }

  /// Quality and audio are chosen in the playlist, so switching reopens it.
  Future<void> _reload() async {
    final stream = session.stream;
    if (stream == null) return;
    await _open(stream, position.value, play: isPlaying || !isReady);
  }

  Future<void> setQuality(int height) async {
    if (height == _settings.qualityHeight) return;
    _settings.setQualityHeight(height);
    await _reload();
  }

  Future<void> setAudioLanguage(String? language) async {
    if (language == _settings.audioLanguage) return;
    _settings.setAudioLanguage(language);
    await _reload();
  }

  // Address renewal --------------------------------------------------------

  /// Swaps in a newer address underneath the player.
  Future<bool> _renew() async {
    // A refusal this early is not about age, and asking again would not help.
    if (session.addressAge < const Duration(minutes: 5)) return false;
    final id = _openedId;
    _renewTriedAt = PlaybackSession.now();
    final url = await session.renewAddress();
    if (url == null || id != _openedId) return false;
    _hls?.adopt(url);
    return true;
  }

  void _renewIfDue() {
    final age = session.addressAge;
    if (age < _renewAfter || session.renewing) return;
    final left = Duration(milliseconds: (durationMs - position.value) ~/ speed);
    if (age + left < ResolvedPlayback.addressLifetime - const Duration(minutes: 2)) return;
    final tried = _renewTriedAt;
    if (tried != null && PlaybackSession.now().difference(tried) < _renewRetry) return;
    unawaited(_renew());
  }

  // Playback ---------------------------------------------------------------

  void _onValue() {
    final v = _value;
    if (v == null || _disposed) return;
    if (v.hasError) {
      debugPrint('Player error: ${v.errorDescription}');
      // Most likely the address ran out, for example after a long pause: start
      // again where it stopped.
      if (session.addressAge > _renewAfter) return unawaited(session.retry());
      return session.playbackFailed(S.current.loadingError);
    }
    if (!v.isInitialized) return;
    // Until a seek lands the player still reports where it was, the end included.
    final settled = _seeksPending == 0;
    if (settled) {
      position.value = v.position.inMilliseconds;
      if ((position.value - _lastSavedMs).abs() >= _saveEveryMs) {
        saveProgress();
        if (v.isPlaying) _renewIfDue();
      }
    }

    final shape = (
      playing: v.isPlaying,
      buffering: v.isBuffering,
      ready: v.isInitialized,
      duration: v.duration.inMilliseconds,
    );
    if (shape != _lastShape) {
      _lastShape = shape;
      unawaited(WakelockPlus.toggle(enable: v.isPlaying).catchError((_) {}));
      _publish();
      notifyListeners();
    }
    if (settled) _report();
    if (settled && showNextCard) session.prepareNext();
    if (settled && v.isCompleted && !_ended) {
      _ended = true;
      saveProgress();
      if (!together && session.next != null && !session.nextDismissed) {
        unawaited(session.playNext());
      }
    }
  }

  void saveProgress() {
    final t = _openedTarget;
    if (t == null || !isReady || durationMs <= 0) return;
    _lastSavedMs = position.value;
    WatchHistoryStore.instance.updateProgress(t.contentId, position.value, durationMs);
  }

  void _report() {
    final v = _value;
    if (v == null || !v.isInitialized) return;
    _reporter?.update(
      _openedStream,
      positionMs: position.value, durationMs: durationMs,
      playing: v.isPlaying, buffering: v.isBuffering);
  }

  Future<void> play() async {
    // After the end, playing before a seek has landed would start over.
    await _seeking;
    if (_ended) {
      _ended = false;
      await seekTo(0);
    }
    _renewIfDue();
    await controller?.play();
    await _applySpeed();
  }

  Future<void> pause() async {
    await controller?.pause();
    saveProgress();
  }

  Future<void> togglePlay() => isPlaying ? pause() : play();

  Future<void> _seeking = Future.value();
  int _seeksPending = 0;

  Future<void> seekTo(int ms) {
    final seek = _seek(ms);
    // A failed seek must not keep play() from working.
    _seeking = seek.catchError((_) {});
    return seek;
  }

  Future<void> _seek(int ms) async {
    if (!isReady) return;
    final target = ms.clamp(0, durationMs);
    position.value = target;
    if (target < durationMs) _ended = false;
    _reporter?.jumped();
    _seeksPending++;
    try {
      await controller?.seekTo(Duration(milliseconds: target));
    } finally {
      _seeksPending--;
      _onValue();
    }
    _publish();
  }

  Future<void> seekBy(int deltaMs) => seekTo(position.value + deltaMs);

  Future<void> setSpeed(double v) async {
    speed = PlaybackSpeed.clamp(v);
    if (!isTv) _settings.setPlaybackSpeed(speed);
    await _applySpeed();
    _publish();
    notifyListeners();
  }

  Future<void> _applySpeed() async {
    try {
      if (isReady) await controller?.setPlaybackSpeed(speed);
    } catch (e) {
      // AVPlayer refuses some rates for some streams; keep playing normally.
      debugPrint('Speed $speed rejected: $e');
      speed = PlaybackSpeed.normal;
      notifyListeners();
    }
  }

  Future<void> setMuted(bool v) async {
    muted = v;
    await _applyVolume();
    notifyListeners();
  }

  double get volume => muted ? 0 : _settings.volume;

  Future<void> setVolume(double v) {
    _settings.setVolume(v);
    return setMuted(false);
  }

  Future<void> setVolumeBoost(int percent) async {
    final before = _settings.volumeBoost;
    _settings.setVolumeBoost(percent);
    if (VolumeBoost.changesPlayer(before, _settings.volumeBoost)) return _reload();
    await _applyVolume();
    notifyListeners();
  }

  Future<void> _applyVolume() async {
    final c = controller;
    if (c == null || !isReady) return;
    try {
      await c.setVolume(volume);
      boostFailed = !await VolumeBoost.apply(c, _settings.volumeBoost);
    } catch (e) {
      debugPrint('Volume not applied: $e');
      boostFailed = _settings.volumeBoost != VolumeBoost.normal;
    }
  }

  // Platform ---------------------------------------------------------------

  void _publish() {
    if (isTv || !isReady) return;
    unawaited(_native.setPipEligible(isPlaying));
    unawaited(_native.updatePlayback(
      title: session.target?.title ?? '',
      playing: isPlaying,
      positionMs: position.value,
      durationMs: durationMs,
      speed: speed,
      hasNext: !together && session.next != null,
    ));
  }

  void _onMediaAction((MediaAction, int) event) {
    if (session.isIdle || guided) return;
    switch (event.$1) {
      case MediaAction.play:
        unawaited(play());
      case MediaAction.pause:
        unawaited(pause());
      case MediaAction.next:
        if (!together) unawaited(session.playNext());
      case MediaAction.previous:
        unawaited(seekTo(0));
      case MediaAction.seek:
        unawaited(seekTo(event.$2));
    }
  }

  void setFullscreen(bool v) {
    if (_fullscreen == v) return;
    _fullscreen = v;
    _applyRefreshRate();
  }

  Future<void> _applyRefreshRate() async {
    if (!_settings.matchRefreshRate || !(_fullscreen || isTv)) {
      return _native.setRefreshRate(null);
    }
    final fps = currentVariant?.frameRate ?? 0;
    if (fps <= 0) return;
    final rate = RefreshRate.choose(fps, await _native.supportedRefreshRates());
    if (!_disposed) await _native.setRefreshRate(rate);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      saveProgress();
      _reporter?.flush();
      if (isPlaying && (isTv || !_settings.backgroundPlayEnabled)) {
        _resumeOnForeground = true;
        unawaited(pause());
      }
    } else if (state == AppLifecycleState.resumed && _resumeOnForeground) {
      _resumeOnForeground = false;
      unawaited(play());
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_close());
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_sync);
    _native.inPip.removeListener(notifyListeners);
    unawaited(_mediaSub.cancel());
    unawaited(_native.setRefreshRate(null));
    position.dispose();
    super.dispose();
  }
}
