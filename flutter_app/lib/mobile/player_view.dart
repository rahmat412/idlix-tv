import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/player/player_helpers.dart';
import '../core/store/player_appearance_store.dart';
import '../core/store/player_settings_store.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import '../platform/mac_window.dart';
import '../platform/native_bridge.dart';
import '../playback/playback_session.dart';
import '../playback/player_engine.dart';
import '../playback/tv_sender.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/starting_view.dart';
import '../ui/subtitle_overlay.dart';
import '../ui/title_logo.dart';
import '../ui/verification_overlay.dart';
import 'episode_sheet.dart';
import 'player_sheets.dart';
import 'player_timeline.dart';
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

/// The player of phones and computers: video, gestures and controls. Fills
/// whatever box it is given; the detail page decides how large that is.
class MobilePlayerView extends StatefulWidget {
  const MobilePlayerView({
    super.key,
    required this.engine,
    required this.fullscreen,
    this.fillsWindow = false,
    required this.onToggleFullscreen,
    required this.onBack,
    required this.onPlayIdle,
    required this.onEditPosition,
    this.previewImage,
    this.title = '',
    this.logoUrl = '',
    this.subtitle,
    this.onPrevious,
    this.chatShown = false,
    this.onToggleChat,
  });

  final PlayerEngine engine;
  final bool fullscreen;

  /// Nothing else is on the page, in full screen or not.
  final bool fillsWindow;
  final VoidCallback onToggleFullscreen, onBack, onPlayIdle, onEditPosition;
  final String? previewImage, subtitle;
  final String title, logoUrl;
  final VoidCallback? onPrevious;

  /// The chat of a room beside the video, when it can be hidden.
  final bool chatShown;
  final VoidCallback? onToggleChat;

  @override
  State<MobilePlayerView> createState() => MobilePlayerViewState();
}

enum _DragKind { scrub, brightness, volume }

class MobilePlayerViewState extends State<MobilePlayerView> {
  final _settings = PlayerSettingsStore.instance;
  final _native = NativeBridge.instance;

  bool _controls = true;
  bool _locked = false;

  /// Paused and left alone.
  bool _away = false;
  bool _onControls = false, _onVolume = false, _panelOpen = false;
  AspectMode _aspect = AspectMode.original;
  Timer? _hide, _feedbackTimer, _accelerate, _secondClick;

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
  ({double side, String? text, IconData? icon})? _feedback;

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
      if (!_wasPlaying) _controls = true;
      _scheduleHide();
    }
  }

  @override
  void dispose() {
    _engine.removeListener(_onEngine);
    _hide?.cancel();
    _feedbackTimer?.cancel();
    _accelerate?.cancel();
    _secondClick?.cancel();
    if (_changedBrightness) _native.setBrightness(null);
    if (!_buttonsShown) MacWindow.showButtons(true);
    super.dispose();
  }

  static const _awayAfter = Duration(seconds: 8);

  bool _buttonsShown = true;

  /// A video that plays has the window to itself.
  void _syncWindowButtons() {
    final show = _controls || !widget.fillsWindow;
    if (show == _buttonsShown) return;
    _buttonsShown = show;
    MacWindow.showButtons(show);
  }

  void _scheduleHide() {
    _hide?.cancel();
    _away = false;
    _syncWindowButtons();
    if (!_controls || _onControls || _panelOpen || !_engine.isReady) return;
    if (!_engine.isPlaying && !widget.fillsWindow) return;
    _hide = Timer(
      _engine.isPlaying ? Duration(milliseconds: _settings.autoHideDelayMs) : _awayAfter, () {
        if (!mounted || _scrubMs != null) return;
        setState(() {
          _controls = false;
          _away = !_engine.isPlaying;
        });
        _syncWindowButtons();
      });
  }

  void _showControls([bool visible = true]) {
    if (_controls != visible || _away) setState(() => _controls = visible);
    _scheduleHide();
  }

  // Keyboard ---------------------------------------------------------------

  bool get _usable => _engine.isReady && !_locked;

  void togglePlay() {
    if (!_usable || _engine.guided) return;
    _flash(icon: _engine.isPlaying ? Icons.pause : Icons.play_arrow);
    _engine.togglePlay();
    _showControls();
  }

  void seek(int seconds) {
    if (!_usable || _engine.guided) return;
    _seekStep(seconds);
    _showControls();
  }

  void changeVolume(double by) {
    if (!_usable) return;
    _engine.setVolume(_engine.volume + by);
    _flash(icon: _volumeIcon, text: '${(_engine.volume * 100).round()}%');
  }

  void toggleMute() {
    if (!_usable) return;
    _engine.setMuted(!_engine.muted);
    _flash(icon: _volumeIcon);
  }

  IconData get _volumeIcon => switch (_engine.volume) {
    0 => Icons.volume_off,
    < 0.5 => Icons.volume_down,
    _ => Icons.volume_up,
  };

  /// Opens a sheet or dialog without the controls vanishing beneath it.
  Future<void> _open(Future<void> Function() show) async {
    _panelOpen = true;
    _scheduleHide();
    await show();
    _panelOpen = false;
    if (mounted) _scheduleHide();
  }

  // Gestures ---------------------------------------------------------------

  void _flash({double side = 0, String? text, IconData? icon}) {
    setState(() => _feedback = (side: side, text: text, icon: icon));
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  void _seekStep(int seconds) {
    _engine.seekBy(seconds * 1000);
    _flash(side: seconds.sign * 0.7, text: '${seconds > 0 ? '+' : '−'}${seconds.abs()}s');
  }

  /// One click plays or pauses, a second right after it changes the size.
  void _onClick(TapUpDetails d) {
    if (d.kind == PointerDeviceKind.touch) return _showControls(!_controls);
    togglePlay();
    if (_secondClick?.isActive ?? false) {
      _secondClick!.cancel();
      widget.onToggleFullscreen();
    } else {
      _secondClick = Timer(kDoubleTapTimeout, () {});
    }
  }

  void _onDoubleTap(Size size) {
    if (_locked) return _showControls();
    if (_zoom > 1) return setState(() => _zoom = 1);
    if (_engine.guided) return _showControls();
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
    if (!_usable || _engine.guided) return;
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
      // Vertical swipes scroll the page if there is any.
      if (horizontal ? _engine.guided : !widget.fillsWindow) return;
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
        if (s.error != null) return _errorView(s.error!);
        if (s.isIdle) return _idleView();
        final player = _playing(box);
        if (!usesMouse) return player;
        return MouseRegion(
          cursor: _controls ? MouseCursor.defer : SystemMouseCursors.none,
          onHover: (_) => _showControls(),
          child: player);
      }),
    ),
  );

  Widget _playing(BoxConstraints box) {
    final started = _session.stream != null && _engine.isReady;
    return Stack(fit: StackFit.expand, children: [
      _video(box),
      if (started) ...[
        PlayerSubtitles(_engine, covered: _controls && !_locked ? _barHeight : 0),
        _gestures(box.biggest),
        if (_feedback != null) _feedbackPill(),
        if (_drag == _DragKind.brightness || _drag == _DragKind.volume) _levelIndicator(),
        ..._overlays(box),
      ] else
        _withBack(StartingView(_session,
          title: widget.title, logoUrl: widget.logoUrl, note: widget.subtitle,
          pictureUrl: widget.previewImage)),
      if (_session.challenge != null) VerificationOverlay(_session),
    ]);
  }

  Widget _gestures(Size size) {
    if (usesMouse) {
      return GestureDetector(behavior: HitTestBehavior.opaque, onTapUp: _onClick);
    }
    final all = widget.fillsWindow;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showControls(_locked || !_controls),
      onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
      onDoubleTap: () => _onDoubleTap(size),
      onLongPressStart: (d) => _onLongPress(d, size),
      onLongPressEnd: (_) => _accelerate?.cancel(),
      onLongPressCancel: () => _accelerate?.cancel(),
      onScaleStart: all ? _onScaleStart : null,
      onScaleUpdate: all ? (d) => _onScaleUpdate(d, size) : null,
      onScaleEnd: all ? _onScaleEnd : null,
      onHorizontalDragStart: all
          ? null
          : (d) => _onScaleStart(ScaleStartDetails(
              localFocalPoint: d.localPosition, pointerCount: 1)),
      onHorizontalDragUpdate: all
          ? null
          : (d) => _onScaleUpdate(
              ScaleUpdateDetails(localFocalPoint: d.localPosition, pointerCount: 1), size),
      onHorizontalDragEnd: all ? null : (_) => _onScaleEnd(ScaleEndDetails()));
  }

  List<Widget> _overlays(BoxConstraints box) => [
    if (_engine.isBuffering)
      const IgnorePointer(
        child: Center(child: CircularProgressIndicator(color: AppColors.red))),
    IgnorePointer(
      child: AnimatedOpacity(
        opacity: _away ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: _awayView())),
    IgnorePointer(
      ignoring: !_controls,
      child: AnimatedOpacity(
        opacity: _controls ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: _locked
            ? _lockedOverlay()
            : usesMouse
            ? _mouseControls(box.maxWidth)
            : _touchControls())),
    if (_scrubMs != null && _drag == _DragKind.scrub)
      IgnorePointer(child: Center(child: _pill(S.current.seekPreview(formatClock(_scrubMs!))))),
    _nextButtons(),
  ];

  Widget _pill(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
  );

  Widget _feedbackPill() {
    final (:side, :text, :icon) = _feedback!;
    return IgnorePointer(
      child: Align(
        alignment: Alignment(side, 0),
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
          if (icon != null)
            CircleAvatar(
              radius: 36, backgroundColor: Colors.black54, foregroundColor: Colors.white,
              child: Icon(icon, size: 40)),
          if (text != null) _pill(text),
        ])));
  }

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
    iconSize: usesMouse ? 32 : 24,
    icon: const Icon(Icons.arrow_back, color: Colors.white),
  );

  Widget _withBack(Widget child) => Stack(fit: StackFit.expand, children: [
    child,
    Align(
      alignment: Alignment.topLeft,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(usesMouse ? 8 : 0), child: _backButton()))),
  ]);

  Widget _idleView() => _withBack(Stack(fit: StackFit.expand, children: [
    Opacity(opacity: 0.7, child: NetImage(widget.previewImage)),
    Center(
      child: IconButton(
        tooltip: S.current.playNow,
        onPressed: widget.onPlayIdle,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black45, foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white, width: 2),
          fixedSize: const Size.square(68)),
        icon: const Icon(Icons.play_arrow, size: 40),
      ),
    ),
  ]));

  /// Says what is on to whoever comes back to a paused video.
  Widget _awayView() => ColoredBox(
    color: const Color(0x99000000),
    child: SafeArea(
      minimum: const EdgeInsets.all(48),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Text(S.current.youAreWatching,
                style: const TextStyle(fontSize: 16, color: AppColors.textMuted)),
              TitleLogo(widget.title, widget.logoUrl, width: 360, height: 110, fontSize: 36),
              if (widget.subtitle case final subtitle?)
                Text(subtitle,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            ])))));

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

  // Controls ---------------------------------------------------------------

  static const _shade = Color(0xCC000000);

  double get _barHeight => usesMouse || widget.fillsWindow ? 112 : 68;

  VoidCallback? _then(VoidCallback? action) => action == null
      ? null
      : () {
          action();
          _scheduleHide();
        };

  Widget _icon(IconData icon, String tooltip, VoidCallback? onPressed, {
    double size = 24, double? box,
  }) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    style: box == null
        ? null
        : IconButton.styleFrom(padding: EdgeInsets.zero, fixedSize: Size.square(box)),
    onPressed: _then(onPressed),
    icon: Icon(icon, size: size, color: onPressed == null ? Colors.white30 : Colors.white));

  // Every control that both layouts share: icon, name and what it does.
  (IconData, String, VoidCallback?) get _playPause => _engine.isPlaying
      ? (Icons.pause, S.current.pauseLabel, _engine.togglePlay)
      : (Icons.play_arrow, S.current.play, _engine.togglePlay);
  (IconData, String, VoidCallback?) get _rewind =>
      (Icons.replay_10, S.current.rewind10s, () => _engine.seekBy(-10000));
  (IconData, String, VoidCallback?) get _forward =>
      (Icons.forward_10, S.current.forward10s, () => _engine.seekBy(10000));
  (IconData, String, VoidCallback?) get _previous =>
      (Icons.skip_previous, S.current.previousEpisode, widget.onPrevious);
  (IconData, String, VoidCallback?) get _next => (
    Icons.skip_next, S.current.nextEpisode, _session.next == null ? null : _session.playNext);
  (IconData, String, VoidCallback?) get _episodes => (
    Icons.video_library_outlined, S.current.episodes,
    () => _open(() => showEpisodes(context, _session.episodes)));
  (IconData, String, VoidCallback?) get _subtitles => (
    _session.activeSubtitle == null ? Icons.subtitles_off_outlined : Icons.subtitles_outlined,
    S.current.audioAndSubtitles,
    () => _open(() => showSubtitleSheet(context, _session, widget.onEditPosition)));
  (IconData, String, VoidCallback?) get _speed => (
    Icons.speed, S.current.playbackSpeed, () => _open(() => showSpeedDialog(context, _engine)));
  (IconData, String, VoidCallback?) get _size => widget.fullscreen
      ? (Icons.fullscreen_exit, S.current.exitFullscreen, widget.onToggleFullscreen)
      : (Icons.fullscreen, S.current.fullscreen, widget.onToggleFullscreen);
  (IconData, String, VoidCallback?) get _mute => (
    _volumeIcon, _engine.muted ? S.current.unmute : S.current.mute,
    () => _engine.setMuted(!_engine.muted));

  /// Everyone in a room watches the same episode.
  bool get _isEpisode => !_engine.together && (_session.target?.isEpisode ?? false);
  bool get _offersEpisodes => !_engine.together && _session.episodes.available;
  bool get _offersPip => _native.supportsPip && _settings.pipButtonEnabled;

  Widget _button((IconData, String, VoidCallback?) c, {double size = 24, double? box}) =>
      _icon(c.$1, c.$2, c.$3, size: size, box: box);

  List<Widget> _topActions({double size = 24}) => [
    if (_offersPip && widget.fillsWindow)
      _icon(Icons.picture_in_picture_alt, S.current.pictureInPicture, _native.enterPip, size: size),
    if (!_engine.together) _icon(Icons.connected_tv, S.current.sendToTv,
      TvSender.canSend(_session.stream?.hlsMasterUrl)
          ? () => _open(() => showSendToTv(
              context, _engine, title: _session.target?.title ?? widget.title))
          : null, size: size),
    if (!widget.fillsWindow && !usesMouse) _button(_subtitles, size: size),
    if (widget.onToggleChat case final toggle?)
      _icon(widget.chatShown ? Icons.chat_bubble : Icons.chat_bubble_outline,
        widget.chatShown ? S.current.hideChat : S.current.showChat, toggle, size: size),
    _icon(Icons.tune, S.current.playerOptions,
      () => _open(() => showPlayerOptions(context, _engine,
        aspect: _aspect, onAspect: (m) => setState(() => _aspect = m))), size: size),
  ];

  /// Controls at the [top] or bottom edge, on a shade that clicks go through.
  Widget _edge({required bool top, required EdgeInsets padding, required Widget child}) => Align(
    alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
    child: Stack(children: [
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: top ? Alignment.topCenter : Alignment.bottomCenter,
                end: top ? Alignment.bottomCenter : Alignment.topCenter,
                colors: const [_shade, Colors.transparent]))))),
      SafeArea(
        top: top,
        bottom: !top,
        child: Padding(
          padding: padding,
          child: MouseRegion(
            onEnter: (_) {
              _onControls = true;
              _scheduleHide();
            },
            onExit: (_) {
              _onControls = false;
              _scheduleHide();
            },
            child: child))),
    ]));

  Widget _progress() => ValueListenableBuilder(
    valueListenable: _engine.position,
    builder: (context, position, _) {
      final duration = _engine.durationMs;
      final shown = (_scrubMs ?? position).clamp(0, duration);
      return Row(spacing: 12, children: [
        Expanded(
          child: IgnorePointer(ignoring: _engine.guided, child: PlayerTimeline(_engine,
            shownMs: shown,
            onDrag: (ms) {
              _hide?.cancel();
              setState(() => _scrubMs = ms);
            },
            onDragEnd: (ms) {
              _engine.seekTo(ms);
              setState(() => _scrubMs = null);
              _scheduleHide();
            }))),
        Tooltip(
          message: S.current.jumpToTime,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: _engine.guided
                ? null
                : () => _open(() => showJumpToTime(context, _engine)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Text(formatClock(duration - shown),
                style: TextStyle(
                  fontSize: usesMouse ? 14 : 12,
                  fontFeatures: const [FontFeature.tabularFigures()])))),
        ),
      ]);
    });

  Widget _mouseControls(double width) {
    final roomy = width >= 700;
    final size = roomy ? 32.0 : 24.0, box = roomy ? 52.0 : 38.0;
    Widget button((IconData, String, VoidCallback?) c) => _button(c, size: size, box: box);
    final side = roomy ? 24.0 : 8.0;
    return Stack(fit: StackFit.expand, children: [
      _edge(
        top: true,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 40),
        child: Row(spacing: 4, children: [
          _backButton(), const Spacer(), ..._topActions(size: 26),
        ])),
      _edge(
        top: false,
        padding: EdgeInsets.fromLTRB(side, 72, side, 8),
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
          _progress(),
          Row(children: [
            if (!_engine.guided) ...[button(_playPause), button(_rewind), button(_forward)],
            _volume(button(_mute), roomy),
            Expanded(child: width >= 900 ? _nowPlaying() : const SizedBox.shrink()),
            if (_isEpisode && roomy) button(_previous),
            if (_isEpisode) button(_next),
            if (_offersEpisodes) button(_episodes),
            button(_subtitles),
            if (!_engine.together) button(_speed),
            button(_size),
          ]),
        ])),
    ]);
  }

  Widget _volume(Widget mute, bool roomy) => MouseRegion(
    onEnter: (_) => setState(() => _onVolume = true),
    onExit: (_) => setState(() => _onVolume = false),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      mute,
      if (_onVolume && roomy)
        SizedBox(
          width: 100,
          child: SliderTheme(
            data: SliderThemeData(
              padding: const EdgeInsets.only(left: 8, right: 12),
              trackHeight: 4,
              activeTrackColor: AppColors.red,
              inactiveTrackColor: Colors.white24,
              thumbColor: AppColors.red,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: SliderComponentShape.noOverlay),
            child: ExcludeFocus(
              child: Semantics(
                label: S.current.volume,
                child: Slider(value: _engine.volume, onChanged: _engine.setVolume))))),
    ]));

  Widget _nowPlaying() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Text.rich(
      TextSpan(children: [
        TextSpan(text: widget.title, style: const TextStyle(fontWeight: FontWeight.bold)),
        if (widget.subtitle case final subtitle?) TextSpan(text: '   $subtitle'),
      ]),
      maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 15)));

  Widget _touchControls() {
    final all = widget.fillsWindow;
    return Stack(fit: StackFit.expand, children: [
      const IgnorePointer(child: ColoredBox(color: Color(0x66000000))),
      SafeArea(
        top: all,
        bottom: all,
        child: Column(children: [
          Row(children: [
            _backButton(),
            Expanded(
              child: Column(
                crossAxisAlignment: all ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                children: [
                  Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                  if (widget.subtitle.isNotBlank)
                    Text(widget.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.white70)),
                ])),
            ..._topActions(),
          ]),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, spacing: all ? 56 : 16, children: [
                  if (_isEpisode && !all) _button(_previous, size: 30),
                  if (!_engine.guided) ...[
                    _button(_rewind, size: all ? 44 : 34),
                    _button(_playPause, size: all ? 72 : 54),
                    _button(_forward, size: all ? 44 : 34),
                  ],
                  if (_isEpisode && !all) _button(_next, size: 30),
                ])))),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: all ? 24 : 12),
            child: _progress()),
          if (all) _named() else _small(),
        ])),
    ]);
  }

  /// Under a small player, where there is no room for names.
  Widget _small() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(children: [
      if (!_engine.together) TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size(44, 36),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        onPressed: _speed.$3,
        child: Text(PlaybackSpeed.format(_engine.speed))),
      _button(_mute, size: 20),
      if (_offersPip)
        _icon(Icons.picture_in_picture_alt, S.current.pictureInPicture, _native.enterPip, size: 20),
      const Spacer(),
      _button(_size),
    ]));

  Widget _named() {
    Widget named((IconData, String, VoidCallback?) c, [String? label]) => TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      onPressed: _then(c.$3),
      icon: Icon(c.$1, size: 22),
      label: Text(label ?? c.$2));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
              if (!_engine.together) named(_speed, '${S.current.speed} (${PlaybackSpeed.format(_engine.speed)})'),
              named((Icons.lock_open, S.current.lock, () {
                _locked = true;
                _showControls();
              })),
              if (_offersEpisodes) named(_episodes),
              named(_subtitles),
              if (!_engine.together && _session.next != null) named(_next),
            ]))),
        _button(_mute),
        _button(_size),
      ]));
  }

  Widget _nextButtons() => ValueListenableBuilder(
    valueListenable: _engine.position,
    builder: (context, _, _) {
      final next = _session.next;
      if (next == null || !_engine.showNextCard || _locked) return const SizedBox.shrink();
      const shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)));
      return Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 0, usesMouse ? 24 : 12, _controls ? _barHeight + 8 : 20),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 8,
              children: [
                Text(upNextLabel(next),
                  style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 8)])),
                Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      shape: shape, backgroundColor: const Color(0xE6333338),
                      foregroundColor: Colors.white),
                    onPressed: _session.dismissNext,
                    child: Text(S.current.watchCredits)),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      shape: shape, backgroundColor: Colors.white, foregroundColor: Colors.black),
                    onPressed: _session.playNext,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(S.current.nextEpisodeIn(_engine.nextInSeconds))),
                ]),
              ]))));
    });
}
