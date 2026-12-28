import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/models/catalog.dart';
import '../core/player/player_helpers.dart';
import '../core/store/auth_session_store.dart';
import '../core/store/player_appearance_store.dart';
import '../core/store/player_settings_store.dart';
import '../l10n/strings.dart';
import '../mobile/media_widgets.dart' show Spinner;
import '../mobile/subtitle_sheet.dart' show subtitleLabel;
import '../playback/playback_session.dart';
import '../playback/player_engine.dart';
import '../playback/volume_boost.dart';
import '../ui/app_colors.dart';
import '../ui/subtitle_overlay.dart';
import '../ui/verification_overlay.dart';
import 'scrub.dart';
import 'tv_account_page.dart';
import 'tv_appearance.dart';
import 'tv_episode_panel.dart';
import 'tv_subtitle_panel.dart';
import 'tv_widgets.dart';

enum _Panel { none, episodes, subtitles, speed, volume, position }

class TvPlayerPage extends StatefulWidget {
  const TvPlayerPage(this.target, {super.key, this.session});
  final PlaybackTarget target;
  final PlaybackSession? session;

  @override
  State<TvPlayerPage> createState() => _TvPlayerPageState();
}

class _TvPlayerPageState extends State<TvPlayerPage> {
  late final PlaybackSession _session = widget.session ?? PlaybackSession();
  late final _engine = PlayerEngine(_session, isTv: true);
  // Listens for keys behind the controls; the arrows must never select it.
  final _root = FocusNode(debugLabel: 'player', skipTraversal: true);
  final _playNode = FocusNode(debugLabel: 'play');
  final _panelKey = GlobalKey<TvSubtitlePanelState>();
  final _accelerator = ScrubAccelerator();
  final _clock = Stopwatch()..start();

  _Panel _panel = _Panel.none;
  bool _controls = false;
  bool _ready = false, _nextCard = false, _resumeAfterEditor = false;
  int? _scrubMs, _jumpMs;
  Timer? _hide, _jump;

  static const _hideAfter = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    _engine.addListener(_onEngine);
    _engine.position.addListener(_onEngine);
    _engine.setFullscreen(true);
    _session.play(widget.target);
  }

  @override
  void dispose() {
    _hide?.cancel();
    _jump?.cancel();
    _engine.position.removeListener(_onEngine);
    _engine.removeListener(_onEngine);
    _engine.dispose();
    _session.dispose();
    _root.dispose();
    _playNode.dispose();
    super.dispose();
  }

  bool get _playable =>
      _session.error == null && (_session.challenge == null || _session.renewing);

  void _onEngine() {
    if (!mounted) return;
    if (_engine.isReady != _ready) {
      _ready = _engine.isReady;
      if (_ready) _show();
    }
    final card = _engine.showNextCard && _scrubMs == null && _panel == _Panel.none;
    if (card != _nextCard) {
      setState(() => _nextCard = card);
      card ? _hideControls() : _focusControls();
    }
  }

  // Controls ---------------------------------------------------------------

  void _show() {
    if (!_playable || !_ready) return;
    final wasHidden = !_controls;
    setState(() => _controls = true);
    if (wasHidden) _focusControls();
    _poke();
  }

  void _hideControls() {
    _hide?.cancel();
    _accelerator.reset();
    setState(() {
      _controls = false;
      _scrubMs = null;
    });
    if (!_nextCard && _panel == _Panel.none) _root.requestFocus();
  }

  void _focusControls() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _panel != _Panel.none || _nextCard) return;
    _controls ? _playNode.requestFocus() : _root.requestFocus();
  });

  /// Restarts the hide timer after any key press.
  void _poke() {
    _hide?.cancel();
    if (!_controls) return;
    _hide = Timer(_hideAfter, () {
      if (mounted && _panel == _Panel.none && _scrubMs == null) _hideControls();
    });
  }

  void _openPanel(_Panel p) {
    _hide?.cancel();
    if (p == _Panel.position) {
      _resumeAfterEditor = _engine.isPlaying;
      _engine.pause();
    }
    // Notifies at once, so not from the panel's own build.
    if (p == _Panel.subtitles) _session.subdl.ensureSearched();
    if (p == _Panel.episodes) _session.episodes.open();
    setState(() => _panel = p);
  }

  void _closePanel() {
    if (_panel == _Panel.position && _resumeAfterEditor) _engine.play();
    setState(() => _panel = _Panel.none);
    _controls = false;
    _show();
  }

  void _playEpisode(Episode e) {
    final change = !_session.episodes.isCurrent(e);
    _closePanel();
    if (!change) return;
    _hideControls();
    _session.episodes.play(e);
  }

  void _back() {
    switch (_panel) {
      // The editor asks about unsaved changes and closes itself.
      case _Panel.position: return;
      case _Panel.subtitles:
        if (!(_panelKey.currentState?.back() ?? false)) _closePanel();
        return;
      case _Panel.episodes || _Panel.speed || _Panel.volume: return _closePanel();
      case _Panel.none:
    }
    if (_nextCard) return _session.dismissNext();
    if (_scrubMs != null) return _cancelScrub();
    if (_controls && _playable) return _hideControls();
    Navigator.of(context).removeRoute(ModalRoute.of(context)!);
  }

  // Keys -------------------------------------------------------------------

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent || !_ready || !_playable) return KeyEventResult.ignored;
    final key = e.logicalKey;
    if (e is KeyDownEvent) {
      switch (key) {
        case LogicalKeyboardKey.mediaPlayPause || LogicalKeyboardKey.space:
          _engine.togglePlay();
          if (_panel == _Panel.none) _show();
          return KeyEventResult.handled;
        case LogicalKeyboardKey.mediaPlay:
          _engine.play();
          return KeyEventResult.handled;
        case LogicalKeyboardKey.mediaPause:
          _engine.pause();
          if (_panel == _Panel.none) _show();
          return KeyEventResult.handled;
      }
    }
    if (_panel != _Panel.none || _nextCard) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.mediaFastForward || key == LogicalKeyboardKey.mediaRewind) {
      _seekBy(key == LogicalKeyboardKey.mediaRewind ? -10 : 10);
      return KeyEventResult.handled;
    }
    if (_controls) {
      _poke();
      return KeyEventResult.ignored;
    }
    switch (key) {
      case LogicalKeyboardKey.arrowLeft: _seekBy(-10);
      case LogicalKeyboardKey.arrowRight: _seekBy(10);
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowDown: _show();
      default:
        if (!isActivateKey(key)) return KeyEventResult.ignored;
        if (e is KeyDownEvent) _show();
    }
    return KeyEventResult.handled;
  }

  void _seekBy(int seconds) {
    _engine.seekBy(seconds * 1000);
    _show();
  }

  KeyEventResult _onSeekKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final direction = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (direction != 0) {
      final step = _accelerator.step(
        direction: direction, durationMs: _engine.durationMs,
        nowMs: _clock.elapsedMilliseconds);
      _poke();
      setState(() => _scrubMs = ((_scrubMs ?? _engine.position.value) + step)
          .clamp(0, _engine.durationMs));
      return KeyEventResult.handled;
    }
    if (isActivateKey(e.logicalKey)) {
      if (e is KeyDownEvent) _scrubMs == null ? _engine.togglePlay() : _commitScrub();
      _poke();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowDown && _scrubMs != null) {
      _cancelScrub();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _commitScrub() {
    final target = _scrubMs!;
    _engine.seekTo(target);
    _engine.play();
    _accelerator.reset();
    _jump?.cancel();
    setState(() {
      _scrubMs = null;
      _jumpMs = target;
    });
    _jump = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _jumpMs = null);
    });
    _playNode.requestFocus();
    _poke();
  }

  void _cancelScrub() {
    _accelerator.reset();
    setState(() => _scrubMs = null);
    _playNode.requestFocus();
    _poke();
  }

  // Layout -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: Scaffold(
      body: Focus(
        focusNode: _root,
        autofocus: true,
        onKeyEvent: _onKey,
        child: ListenableBuilder(
          listenable: Listenable.merge([_engine, PlayerAppearanceStore.instance]),
          builder: (context, _) => ColoredBox(
            color: Color(PlayerAppearanceStore.instance.value.backgroundColor),
            child: Stack(fit: StackFit.expand, children: _layers()))))));

  List<Widget> _layers() {
    final s = S.current;
    if (!_playable && _session.challenge != null) return [VerificationOverlay(_session)];
    if (_session.error != null) return [_error(s)];
    if (_session.loading || !_ready) {
      return [
        Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 16, children: [
          Text(_session.target?.title ?? widget.target.title, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const Spinner(),
          Text(
            _session.stream == null && _session.countdown > 0
                ? s.startingInSeconds(_session.countdown)
                : s.loadingSecureStream,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
        ]),
      ];
    }
    return [
      Center(
        child: AspectRatio(
          aspectRatio: _engine.videoAspect, child: VideoPlayer(_engine.controller!))),
      if (_panel != _Panel.position) PlayerSubtitles(_engine),
      if (_engine.isBuffering) const Spinner(),
      if (_jumpMs != null)
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black87, borderRadius: BorderRadius.circular(8)),
            child: Text(s.jumpingTo(formatClock(_jumpMs!)),
              style: const TextStyle(fontWeight: FontWeight.bold)))),
      if (_controls && _panel != _Panel.position)
        ExcludeFocus(excluding: _panel != _Panel.none, child: _controlsLayer(s)),
      if (_nextCard) _next(s),
      if (_panel == _Panel.subtitles)
        TvSubtitlePanel(
          key: _panelKey, session: _session, onClose: _closePanel,
          onEditPosition: () => _openPanel(_Panel.position)),
      if (_panel == _Panel.episodes) TvEpisodePanel(_session.episodes, onPick: _playEpisode),
      if (_panel == _Panel.speed) _speed(s),
      if (_panel == _Panel.volume) _volume(s),
      if (_panel == _Panel.position)
        TvPositionEditor(
          onClose: _closePanel, cues: _engine.cues.at(_engine.position.value)),
      if (_session.challenge != null) VerificationOverlay(_session),
    ];
  }

  Widget _controlsLayer(S s) {
    final subtitle = _session.activeSubtitle;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          stops: [0, 0.3, 0.6, 1],
          colors: [Color(0xCC000000), Colors.transparent, Colors.transparent, Color(0xE6000000)])),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(_session.target?.title ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            if (_scrubMs != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.red, borderRadius: BorderRadius.circular(4)),
                child: Text(s.seekMode,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
          ]),
          const Spacer(),
          ValueListenableBuilder(
            valueListenable: _engine.position,
            builder: (_, position, _) => _SeekBar(
              positionMs: position, scrubMs: _scrubMs,
              bufferedMs: _engine.bufferedMs, durationMs: _engine.durationMs,
              onKeyEvent: _onSeekKey)),
          const SizedBox(height: 14),
          Row(spacing: 12, children: [
            TvButton(
              label: _engine.isPlaying ? s.pauseLabel : s.play,
              icon: _engine.isPlaying ? Icons.pause : Icons.play_arrow,
              iconOnly: true, focusNode: _playNode, style: TvButtonStyle.primary,
              onPressed: () {
                _engine.togglePlay();
                _poke();
              }),
            TvButton(label: '-10s', icon: Icons.replay_10, onPressed: () => _seekBy(-10)),
            TvButton(label: '+10s', icon: Icons.forward_10, onPressed: () => _seekBy(10)),
            Flexible(
              child: TvButton(
                label: 'Sub: ${subtitle == null ? 'OFF' : subtitleLabel(subtitle)}',
                icon: Icons.subtitles, selected: subtitle != null,
                onPressed: () => _openPanel(_Panel.subtitles))),
            if (_session.episodes.available)
              TvButton(
                label: s.episodes, icon: Icons.playlist_play,
                onPressed: () => _openPanel(_Panel.episodes)),
            TvButton(
              label: PlaybackSpeed.format(_engine.speed), icon: Icons.speed,
              onPressed: () => _openPanel(_Panel.speed)),
            if (VolumeBoost.supported)
              TvButton(
                label: '${PlayerSettingsStore.instance.volumeBoost}%', icon: Icons.volume_up,
                onPressed: () => _openPanel(_Panel.volume)),
          ]),
        ])));
  }

  Widget _next(S s) => Align(
    alignment: Alignment.bottomRight,
    child: Container(
      width: 360,
      margin: const EdgeInsets.all(40),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xF21F1F1F), borderRadius: BorderRadius.circular(10)),
      child: FocusScope(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(s.nextEpisode,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            Text(upNextLabel(_session.next!), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ValueListenableBuilder(
              valueListenable: _engine.position,
              builder: (_, _, _) => Text(s.nextEpisodeInSeconds(_engine.nextInSeconds),
                style: const TextStyle(fontSize: 12, color: AppColors.red))),
            Row(spacing: 10, children: [
              TvButton(
                label: s.playNextEpisode, icon: Icons.skip_next, autofocus: true,
                style: TvButtonStyle.primary, onPressed: _session.playNext),
              TvButton(label: s.dismiss, onPressed: _session.dismissNext),
            ]),
          ]))));

  Widget _speed(S s) => TvSidePanel(
    width: 280,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
      Text(s.playbackSpeed,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      for (final (value, label) in [
        (0.5, s.speedSlow), (1.0, s.speedNormal), (2.0, s.speedFast),
      ])
        TvButton(
          label: label,
          selected: _engine.speed == value,
          // Any other saved speed starts on "normal".
          autofocus: _engine.speed == value ||
              (value == 1.0 && _engine.speed != 0.5 && _engine.speed != 2.0),
          onPressed: () {
            _engine.setSpeed(value);
            _closePanel();
          }),
    ]));

  Widget _volume(S s) {
    final current = PlayerSettingsStore.instance.volumeBoost;
    return TvSidePanel(
      width: 280,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
        Text(s.volumeBoost,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        for (final v in PlayerSettingsStore.volumeBoostOptions)
          TvButton(
            label: s.volumeBoostLabel(v), selected: v == current, autofocus: v == current,
            onPressed: () async {
              await _engine.setVolumeBoost(v);
              // The panel stays open to say why nothing changed.
              if (mounted && !_engine.boostFailed) _closePanel();
            }),
        if (_engine.boostFailed)
          Text(s.volumeBoostFailed,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      ]));
  }

  Widget _error(S s) => FocusScope(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
          const Icon(Icons.error_outline, size: 44, color: AppColors.red),
          Text(_session.error!, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14)),
          Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
            TvButton(
              label: s.tryAgain, icon: Icons.refresh, autofocus: true,
              style: TvButtonStyle.primary,
              onPressed: () {
                _root.requestFocus();
                _session.retry();
              }),
            if (!AuthSessionStore.instance.isAuthenticated)
              TvButton(
                label: s.accountSignInToUnlock, icon: Icons.person,
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: TvAccountPage())))),
            TvButton(label: s.back, onPressed: _back),
          ]),
        ]))));
}

class _SeekBar extends StatelessWidget {
  const _SeekBar({
    required this.positionMs, required this.scrubMs, required this.bufferedMs,
    required this.durationMs, required this.onKeyEvent,
  });
  final int positionMs, bufferedMs, durationMs;
  final int? scrubMs;
  final FocusOnKeyEventCallback onKeyEvent;

  double _part(int ms) => durationMs <= 0 ? 0 : (ms / durationMs).clamp(0, 1).toDouble();

  @override
  Widget build(BuildContext context) {
    final shown = scrubMs ?? positionMs;
    final delta = shown - positionMs;
    return TvFocusable(
      onKeyEvent: onKeyEvent,
      semanticLabel: formatClock(shown),
      builder: (_, focused) => Column(children: [
        SizedBox(
          height: 40,
          child: scrubMs == null
              ? null
              : Align(
                  alignment: Alignment(_part(shown) * 2 - 1, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black87, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      '${formatClock(shown)}  (${delta < 0 ? '-' : '+'}${formatClock(delta.abs())})'
                      '  •  ${S.current.pressOkToPlay}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))))),
        SizedBox(
          height: 18,
          child: LayoutBuilder(builder: (_, box) {
            final h = focused ? 8.0 : 4.0;
            Widget bar(double part, Color color) => Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: box.maxWidth * part, height: h,
                decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(h / 2))));
            return Stack(clipBehavior: Clip.none, children: [
              bar(1, Colors.white24),
              bar(_part(bufferedMs), Colors.white38),
              bar(_part(shown), AppColors.red),
              if (focused)
                Positioned(
                  left: box.maxWidth * _part(shown) - 9, top: 0,
                  child: const CircleAvatar(radius: 9, backgroundColor: Colors.white)),
            ]);
          })),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(formatClock(shown), style: const TextStyle(fontSize: 12)),
          Text(formatClock(durationMs),
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ]),
      ]));
  }
}
