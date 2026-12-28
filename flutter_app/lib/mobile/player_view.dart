import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/player/player_helpers.dart';
import '../core/store/player_appearance_store.dart';
import '../core/store/player_settings_store.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import '../platform/native_bridge.dart';
import '../playback/playback_session.dart';
import '../playback/player_engine.dart';
import '../playback/tv_sender.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/subtitle_overlay.dart';
import '../ui/verification_overlay.dart';
import 'player_sheets.dart';
import 'send_to_tv_sheet.dart';
import 'subtitle_sheet.dart';

enum AspectMode {
  original(null, null),
  ratio4x3('4:3', 4 / 3),
  ratio16x9('16:9', 16 / 9),
  ratio21x9('21:9', 21 / 9),
  stretch(null, null);

  const AspectMode(this._label, this.ratio);
  final String? _label;
  final double? ratio;
  String get label =>
      _label ?? (this == original ? S.current.aspectOriginal : S.current.aspectStretch);
}

/// Touch player: video, gestures and controls. Fills whatever box it is given;
/// the detail page decides whether that is 16:9 or the full screen.
class MobilePlayerView extends StatefulWidget {
  const MobilePlayerView({
    super.key,
    required this.engine,
    required this.fullscreen,
    required this.onToggleFullscreen,
    required this.onBack,
    required this.onPlayIdle,
    required this.onEditPosition,
    this.previewImage,
    this.title = '',
    this.subtitle,
    this.onPrevious,
    this.upNext = const [],
  });

  final PlayerEngine engine;
  final bool fullscreen;
  final VoidCallback onToggleFullscreen, onBack, onPlayIdle, onEditPosition;
  final String? previewImage, subtitle;
  final String title;
  final VoidCallback? onPrevious;
  final List<UpNextEntry> upNext;

  @override
  State<MobilePlayerView> createState() => _MobilePlayerViewState();
}

enum _DragKind { scrub, brightness, volume }

class _MobilePlayerViewState extends State<MobilePlayerView> {
  final _settings = PlayerSettingsStore.instance;
  final _native = NativeBridge.instance;

  bool _controls = true;
  bool _locked = false;
  AspectMode _aspect = AspectMode.original;
  Timer? _hide, _feedbackTimer, _accelerate;

  double _zoom = 1, _zoomStart = 1;
  int? _scrubMs;
  int _scrubStart = 0;
  _DragKind? _drag;
  double _level = 0;
  bool _changedBrightness = false;
  Offset _downAt = Offset.zero;
  Offset _doubleTapAt = Offset.zero;
  Offset _panned = Offset.zero;
  int _pointers = 0;
  ({bool forward, int seconds})? _feedback;

  PlayerEngine get _engine => widget.engine;
  PlaybackSession get _session => _engine.session;

  @override
  void initState() {
    super.initState();
    _engine.addListener(_onEngine);
    _scheduleHide();
  }

  bool _wasPlaying = false;
  void _onEngine() {
    if (_engine.isPlaying != _wasPlaying) {
      _wasPlaying = _engine.isPlaying;
      _scheduleHide();
    }
  }

  @override
  void dispose() {
    _engine.removeListener(_onEngine);
    _hide?.cancel();
    _feedbackTimer?.cancel();
    _accelerate?.cancel();
    if (_changedBrightness) _native.setBrightness(null);
    super.dispose();
  }

  void _scheduleHide() {
    _hide?.cancel();
    if (!_controls || !_engine.isPlaying) return;
    _hide = Timer(Duration(milliseconds: _settings.autoHideDelayMs), () {
      if (mounted && _scrubMs == null) setState(() => _controls = false);
    });
  }

  void _showControls([bool visible = true]) {
    setState(() => _controls = visible);
    _scheduleHide();
  }

  /// Opens a sheet or dialog without the controls vanishing beneath it.
  Future<void> _open(Future<void> Function() show) async {
    _hide?.cancel();
    await show();
    if (mounted) _scheduleHide();
  }

  // Gestures ---------------------------------------------------------------

  void _flash({required bool forward, required int seconds}) {
    setState(() => _feedback = (forward: forward, seconds: seconds));
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  void _seekStep(int seconds) {
    _engine.seekBy(seconds * 1000);
    _flash(forward: seconds > 0, seconds: seconds.abs());
  }

  void _onDoubleTap(Size size) {
    if (_locked) return _showControls();
    if (_zoom > 1) return setState(() => _zoom = 1);
    final step = _settings.doubleTapIntervalSec;
    final third = _doubleTapAt.dx / size.width;
    if (third < 1 / 3) {
      _seekStep(-step);
    } else if (third > 2 / 3) {
      _seekStep(step);
    } else {
      _engine.togglePlay();
      _showControls();
    }
  }

  /// Holding a side seeks faster and faster.
  void _onLongPress(LongPressStartDetails d, Size size) {
    if (_locked || !_engine.isReady) return;
    final third = d.localPosition.dx / size.width;
    if (third >= 1 / 3 && third <= 2 / 3) return;
    final sign = third < 1 / 3 ? -1 : 1;
    var step = 2;
    _accelerate?.cancel();
    _accelerate = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _seekStep(sign * step);
      if (step < 10) step++;
    });
  }

  void _onScaleStart(ScaleStartDetails d) {
    _pointers = d.pointerCount;
    _downAt = d.localFocalPoint;
    _panned = Offset.zero;
    _zoomStart = _zoom;
    _drag = null;
  }

  Future<void> _beginDrag(_DragKind kind) async {
    _drag = kind;
    if (kind == _DragKind.scrub) {
      _scrubStart = _engine.position.value;
      setState(() => _scrubMs = _scrubStart);
      return;
    }
    final current = kind == _DragKind.volume
        ? await _native.getVolume()
        : await _native.getBrightness();
    // Platforms without the native channel have nothing to adjust.
    if (!mounted || _drag != kind) return;
    current == null ? _drag = null : setState(() => _level = current);
  }

  void _onScaleUpdate(ScaleUpdateDetails d, Size size) {
    if (_locked || !_engine.isReady) return;
    if (d.pointerCount > 1 || _pointers > 1) {
      _pointers = 2;
      setState(() => _zoom = (_zoomStart * d.scale).clamp(1.0, 3.0));
      return;
    }
    final before = _panned;
    _panned = d.localFocalPoint - _downAt;
    final horizontal = _panned.dx.abs() > _panned.dy.abs();
    if (_drag == null) {
      if (_panned.distance < 14) return;
      // Vertical swipes scroll the page unless the player is fullscreen.
      if (!horizontal && !widget.fullscreen) return;
      _beginDrag(horizontal
          ? _DragKind.scrub
          : _downAt.dx < size.width / 2
          ? _DragKind.brightness
          : _DragKind.volume);
      return;
    }
    switch (_drag!) {
      case _DragKind.scrub:
        // A full swipe covers 90 s, so short films and long ones feel alike.
        final target = _scrubStart + (_panned.dx / size.width * 90000).round();
        setState(() => _scrubMs = target.clamp(0, _engine.durationMs));
      case _DragKind.brightness || _DragKind.volume:
        final delta = (before.dy - _panned.dy) / size.height;
        setState(() => _level = (_level + delta).clamp(0.0, 1.0));
        if (_drag == _DragKind.volume) {
          _native.setVolume(_level);
        } else {
          _changedBrightness = true;
          _native.setBrightness(_level.clamp(0.01, 1.0));
        }
    }
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_drag == _DragKind.scrub && _scrubMs != null) _engine.seekTo(_scrubMs!);
    setState(() {
      _drag = null;
      _scrubMs = null;
    });
    _scheduleHide();
  }

  // Layout -----------------------------------------------------------------

  Widget _video(BoxConstraints box) {
    final c = _engine.controller;
    if (c == null || !_engine.isReady) return const SizedBox.expand();
    final player = VideoPlayer(c);
    return ClipRect(
      child: Transform.scale(
        scale: _zoom,
        child: _aspect == AspectMode.stretch
            ? SizedBox.expand(child: player)
            : Center(
                child: AspectRatio(
                  aspectRatio: _aspect.ratio ?? _engine.videoAspect, child: player)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      _engine, _native.inPip, PlayerAppearanceStore.instance, _settings,
    ]),
    builder: (context, _) => ColoredBox(
      color: Color(PlayerAppearanceStore.instance.value.backgroundColor),
      child: LayoutBuilder(builder: (context, box) {
        if (_native.inPip.value) {
          return Stack(fit: StackFit.expand, children: [_video(box), PlayerSubtitles(_engine)]);
        }
        final s = _session;
        if (s.challenge != null && !s.renewing) return VerificationOverlay(s);
        if (s.error != null) return _errorView(s.error!);
        if (s.isIdle) return _idleView();
        final size = box.biggest;
        final playing = s.stream != null;
        return Stack(fit: StackFit.expand, children: [
          if (!_engine.isReady)
            Opacity(opacity: 0.35, child: NetImage(widget.previewImage)),
          _video(box),
          PlayerSubtitles(_engine),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showControls(_locked || !_controls),
            onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
            onDoubleTap: () => _onDoubleTap(size),
            onLongPressStart: (d) => _onLongPress(d, size),
            onLongPressEnd: (_) => _accelerate?.cancel(),
            onLongPressCancel: () => _accelerate?.cancel(),
            onScaleStart: widget.fullscreen ? _onScaleStart : null,
            onScaleUpdate: widget.fullscreen ? (d) => _onScaleUpdate(d, size) : null,
            onScaleEnd: widget.fullscreen ? _onScaleEnd : null,
            onHorizontalDragStart: widget.fullscreen
                ? null
                : (d) => _onScaleStart(ScaleStartDetails(
                    localFocalPoint: d.localPosition, pointerCount: 1)),
            onHorizontalDragUpdate: widget.fullscreen
                ? null
                : (d) => _onScaleUpdate(
                    ScaleUpdateDetails(localFocalPoint: d.localPosition, pointerCount: 1), size),
            onHorizontalDragEnd: widget.fullscreen
                ? null
                : (_) => _onScaleEnd(ScaleEndDetails()),
          ),
          if (_feedback != null) _seekFeedback(),
          if (_drag == _DragKind.brightness || _drag == _DragKind.volume) _levelIndicator(),
          if (!playing || !_engine.isReady) _loadingView() else ..._overlays(),
          if (s.challenge != null) VerificationOverlay(s),
        ]);
      }),
    ),
  );

  List<Widget> _overlays() => [
    if (_engine.isBuffering)
      const IgnorePointer(
        child: Center(child: CircularProgressIndicator(color: AppColors.red))),
    IgnorePointer(
      ignoring: !_controls,
      child: AnimatedOpacity(
        opacity: _controls ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: _locked ? _lockedOverlay() : _controlsOverlay(),
      ),
    ),
    if (_scrubMs != null && _drag == _DragKind.scrub)
      IgnorePointer(
        child: Center(
          child: _pill(S.current.seekPreview(formatClock(_scrubMs!))))),
    _nextCard(),
  ];

  Widget _pill(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
  );

  Widget _seekFeedback() => IgnorePointer(
    child: Align(
      alignment: Alignment(_feedback!.forward ? 0.7 : -0.7, 0),
      child: _pill('${_feedback!.forward ? '+' : '−'}${_feedback!.seconds}s'),
    ),
  );

  Widget _levelIndicator() {
    final volume = _drag == _DragKind.volume;
    return IgnorePointer(
      child: Align(
        alignment: Alignment(volume ? 0.85 : -0.85, 0),
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
          Icon(volume ? Icons.volume_up : Icons.brightness_6, size: 22),
          SizedBox(
            height: 100, width: 5,
            child: RotatedBox(
              quarterTurns: 3,
              child: LinearProgressIndicator(
                value: _level, color: AppColors.red, backgroundColor: Colors.white24)),
          ),
          Text('${(_level * 100).round()}%', style: const TextStyle(fontSize: 12)),
        ]),
      ),
    );
  }

  Widget _backButton() => IconButton(
    onPressed: widget.onBack,
    tooltip: S.current.back,
    icon: const Icon(Icons.arrow_back, color: Colors.white),
  );

  Widget _withBack(Widget child) => Stack(fit: StackFit.expand, children: [
    child,
    Align(alignment: Alignment.topLeft, child: SafeArea(child: _backButton())),
  ]);

  Widget _idleView() => _withBack(Stack(fit: StackFit.expand, children: [
    Opacity(opacity: 0.7, child: NetImage(widget.previewImage)),
    Center(
      child: IconButton.filled(
        tooltip: S.current.playNow,
        onPressed: widget.onPlayIdle,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.red, foregroundColor: Colors.white,
          fixedSize: const Size.square(64)),
        icon: const Icon(Icons.play_arrow, size: 36),
      ),
    ),
  ]));

  Widget _loadingView() {
    final n = _session.countdown;
    return _withBack(Center(
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
        const CircularProgressIndicator(color: AppColors.red),
        Text(
          _session.stream == null && n > 0
              ? S.current.startingInSeconds(n)
              : S.current.loadingSecureStream,
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
      ]),
    ));
  }

  Widget _errorView(String message) => _withBack(Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 10, children: [
        Text(S.current.failedToPlay,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        Text(message,
          textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        FilledButton(onPressed: _session.retry, child: Text(S.current.tryAgain)),
      ]),
    ),
  ));

  Widget _lockedOverlay() => _withBack(Center(
    child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
      IconButton.filled(
        tooltip: S.current.unlockPlayer,
        onPressed: () {
          _locked = false;
          _showControls();
        },
        style: IconButton.styleFrom(
          backgroundColor: Colors.black54, foregroundColor: Colors.white),
        icon: const Icon(Icons.lock),
      ),
      Text(S.current.playerLocked, style: const TextStyle(fontWeight: FontWeight.bold)),
      Text(S.current.playerLockedHint,
        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
    ]),
  ));

  Widget _icon(IconData icon, String tooltip, VoidCallback? onPressed, {Color? color, double size = 22}) =>
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: tooltip,
        onPressed: onPressed == null
            ? null
            : () {
                onPressed();
                _scheduleHide();
              },
        icon: Icon(icon, size: size, color: onPressed == null ? Colors.white30 : color ?? Colors.white),
      );

  Widget _controlsOverlay() {
    final s = S.current;
    final compact = !widget.fullscreen;
    return Stack(fit: StackFit.expand, children: [
      const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0xB3000000), Color(0x33000000), Color(0xCC000000)]),
          ),
        ),
      ),
      SafeArea(
        top: widget.fullscreen,
        bottom: widget.fullscreen,
        child: Column(children: [
          Row(children: [
            _backButton(),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                if (widget.subtitle.isNotBlank)
                  Text(widget.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ]),
            ),
            _icon(Icons.connected_tv, s.sendToTv,
              TvSender.canSend(_session.stream?.hlsMasterUrl)
                  ? () => _open(() => showSendToTv(context, _engine, title: _session.target?.title ?? widget.title))
                  : null),
            _icon(Icons.closed_caption, s.audioAndSubtitles,
              () => _open(() => showSubtitleSheet(context, _session, widget.onEditPosition)),
              color: _session.activeSubtitle != null ? AppColors.red : null),
            _icon(Icons.tune, s.playerOptions,
              () => _open(() => showPlayerOptions(context, _engine,
                aspect: _aspect,
                onAspect: (m) => setState(() => _aspect = m)))),
            _icon(Icons.lock_open, s.lockPlayer, () {
              _locked = true;
              _showControls();
            }),
          ]),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(mainAxisSize: MainAxisSize.min, spacing: compact ? 4 : 16, children: [
                Row(mainAxisSize: MainAxisSize.min, spacing: 28, children: [
                  _icon(Icons.replay_10, s.rewind10s, () => _engine.seekBy(-10000), size: 32),
                  IconButton.filled(
                    tooltip: s.play,
                    onPressed: _engine.togglePlay,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.red, foregroundColor: Colors.white,
                      fixedSize: Size.square(compact ? 52 : 64)),
                    icon: Icon(_engine.isPlaying ? Icons.pause : Icons.play_arrow, size: 34),
                  ),
                  _icon(Icons.forward_10, s.forward10s, () => _engine.seekBy(10000), size: 32),
                ]),
                Row(mainAxisSize: MainAxisSize.min, spacing: 20, children: [
                  if (_session.target?.isEpisode ?? false)
                    _icon(Icons.skip_previous, s.previousEpisode, widget.onPrevious),
                  _icon(Icons.schedule, s.jumpToTime,
                    () => _open(() => showJumpToTime(context, _engine))),
                  if (widget.upNext.isNotEmpty)
                    _icon(Icons.playlist_play, s.upNext,
                      () => _open(() => showUpNext(context, widget.upNext))),
                ]),
              ]),
            ),
          ),
          _bottomBar(),
        ]),
      ),
    ]);
  }

  Widget _bottomBar() {
    final s = S.current;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ValueListenableBuilder(
        valueListenable: _engine.position,
        builder: (context, position, _) {
          final duration = _engine.durationMs;
          final shown = (_scrubMs ?? position).clamp(0, duration);
          return Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 26,
              child: SliderTheme(
                data: const SliderThemeData(
                  trackHeight: 3,
                  activeTrackColor: AppColors.red,
                  secondaryActiveTrackColor: Colors.white54,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: AppColors.red,
                  thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
                ),
                child: Slider(
                  max: duration <= 0 ? 1 : duration.toDouble(),
                  value: shown.toDouble(),
                  secondaryTrackValue: _engine.bufferedMs.clamp(0, duration).toDouble(),
                  semanticFormatterCallback: (v) => formatClock(v.round()),
                  onChangeStart: (_) => _hide?.cancel(),
                  onChanged: (v) => setState(() => _scrubMs = v.round()),
                  onChangeEnd: (v) {
                    _engine.seekTo(v.round());
                    setState(() => _scrubMs = null);
                    _scheduleHide();
                  },
                ),
              ),
            ),
            Row(children: [
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('${formatClock(shown)} / ${formatClock(duration)}',
                    style: const TextStyle(fontSize: 11)),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                onPressed: () => _open(() => showSpeedDialog(context, _engine)),
                child: Text(PlaybackSpeed.format(_engine.speed)),
              ),
              if (_native.supportsPip && _settings.pipButtonEnabled)
                _icon(Icons.picture_in_picture_alt, s.pictureInPicture, _native.enterPip, size: 20),
              _icon(_engine.muted ? Icons.volume_off : Icons.volume_up,
                _engine.muted ? s.unmute : s.mute,
                () => _engine.setMuted(!_engine.muted), size: 20),
              if (_session.next != null)
                _icon(Icons.skip_next, s.nextEpisode, _session.playNext),
              _icon(widget.fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                widget.fullscreen ? s.exitFullscreen : s.fullscreen, widget.onToggleFullscreen),
            ]),
          ]);
        },
      ),
    );
  }

  Widget _nextCard() => ValueListenableBuilder(
    valueListenable: _engine.position,
    builder: (context, _, _) {
      final next = _session.next;
      if (next == null || !_engine.showNextCard || _locked) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.bottomRight,
        child: Container(
          width: 220,
          margin: EdgeInsets.only(right: 12, bottom: _controls ? 72 : 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(S.current.nextEpisodeInSeconds(_engine.nextInSeconds),
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              Text(upNextLabel(next), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              Row(children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    onPressed: _session.playNext,
                    child: Text(S.current.nextEpisodeButtonLabel, maxLines: 1,
                      style: const TextStyle(fontSize: 12)),
                  ),
                ),
                TextButton(
                  onPressed: _session.dismissNext,
                  child: Text(S.current.dismiss, style: const TextStyle(fontSize: 12))),
              ]),
            ],
          ),
        ),
      );
    },
  );
}
