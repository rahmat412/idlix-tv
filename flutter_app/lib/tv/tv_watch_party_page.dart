import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/models/watch_party.dart';
import '../core/repository/watch_parties.dart';
import '../l10n/strings.dart';
import '../mobile/media_widgets.dart' show Spinner;
import '../playback/party_talk.dart';
import '../playback/playback_session.dart';
import '../playback/player_engine.dart';
import '../playback/watch_party.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/party_card.dart';
import '../ui/party_chat.dart';
import '../ui/starting_view.dart';
import '../ui/subtitle_overlay.dart';
import '../ui/verification_overlay.dart';
import 'tv_widgets.dart';

/// A room on the whole screen. Any key shows who is there.
class TvWatchPartyPage extends StatefulWidget {
  const TvWatchPartyPage(this.room, {super.key, this.sources, this.api});
  final PartyRoom room;

  /// Injected by tests.
  final PlaybackSources? sources;
  final WatchPartiesApi? api;

  @override
  State<TvWatchPartyPage> createState() => _TvWatchPartyPageState();
}

class _TvWatchPartyPageState extends State<TvWatchPartyPage> {
  late final _session = PlaybackSession(sources: widget.sources);
  late final _engine = PlayerEngine(_session, isTv: true, together: true);
  late final _party =
      WatchParty(widget.room.id, _engine, room: widget.room, api: widget.api);
  final _root = FocusNode(debugLabel: 'party', skipTraversal: true);
  final _first = FocusNode(debugLabel: 'party first');
  bool _shown = false, _chatting = true;
  Timer? _hide;

  static const _hideAfter = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    _engine.setFullscreen(true);
    _party.join();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _party.dispose();
    _engine.dispose();
    _session.dispose();
    _root.dispose();
    _first.dispose();
    super.dispose();
  }

  void _show() {
    final wasShown = _shown;
    setState(() => _shown = true);
    _hide?.cancel();
    _hide = Timer(_hideAfter, _hideInfo);
    if (wasShown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shown) _first.requestFocus();
    });
  }

  void _hideInfo() {
    _hide?.cancel();
    if (!mounted) return;
    setState(() => _shown = false);
    _root.requestFocus();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || !_engine.isReady || _session.challenge != null) {
      return KeyEventResult.ignored;
    }
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_party.canControl && e is KeyDownEvent && key == LogicalKeyboardKey.mediaPlayPause) {
      _engine.togglePlay();
    }
    final wasShown = _shown;
    _show();
    return wasShown ? KeyEventResult.ignored : KeyEventResult.handled;
  }

  Future<void> _back() async {
    if (_shown) return _hideInfo();
    await _leave();
  }

  Future<void> _leave() async {
    if (_party.canControl && _party.state == PartyState.live) {
      final s = S.current;
      final end = await showTvDialog<bool>(context,
        title: s.leaveRoomTitle, message: s.leaveRoomMessage,
        actions: [(s.endRoom, true), (s.leaveRoom, false)]);
      if (end == null || !mounted) return;
      if (end) {
        try {
          await _party.endForAll();
        } catch (e) {
          debugPrint('Room not ended: ${e.runtimeType}');
        }
      }
    }
    if (mounted) Navigator.of(context).removeRoute(ModalRoute.of(context)!);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _root,
        autofocus: true,
        onKeyEvent: _onKey,
        child: ListenableBuilder(
          listenable: Listenable.merge([_party, _engine]),
          builder: (_, _) => Stack(fit: StackFit.expand, children: _layers())))));

  List<Widget> _layers() {
    final s = S.current, room = _party.room ?? widget.room;
    final message = switch (_party.state) {
      PartyState.ended => s.roomEnded,
      PartyState.failed => s.roomNotJoined,
      _ => _session.error,
    };
    if (message != null) return [_message(message)];
    if (_session.isIdle) {
      return [
        Opacity(opacity: 0.3, child: NetImage(room.backdropUrl)),
        const Spinner(),
      ];
    }
    if (_session.loading || !_engine.isReady) {
      return [
        StartingView(_session,
          title: room.title, note: _session.target?.episodeTitle, pictureUrl: room.backdropUrl),
        if (_session.challenge != null) VerificationOverlay(_session),
      ];
    }
    final notice = _party.state == PartyState.reconnecting
        ? s.reconnecting
        : _party.waitsForHost ? s.waitingForHost : null;
    return [
      Center(
        child: AspectRatio(
          aspectRatio: _engine.videoAspect, child: VideoPlayer(_engine.controller!))),
      PlayerSubtitles(_engine),
      if (_engine.isBuffering) const Spinner(),
      if (_chatting) _TvPartyChat(_party.talk, room, showAll: _shown),
      if (notice != null)
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black87, borderRadius: BorderRadius.circular(8)),
            child: Text(notice, style: const TextStyle(fontWeight: FontWeight.bold)))),
      if (_shown) _info(s, room),
      if (_session.challenge != null) VerificationOverlay(_session),
    ];
  }

  Widget _info(S s, PartyRoom room) {
    final subtitled = _session.activeSubtitle != null;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(40, 60, 40, 28),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Colors.transparent, Color(0xF2000000)])),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(partyTitle(room),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text([
              _party.canControl ? s.youHost : s.hostedBy(room.host),
              s.watchingOf(_party.talk.count, room.capacity),
              if (!room.hostPresent) s.hostAway,
            ].join(' • '), style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (_party.canControl) ...[
                TvButton(
                  compact: true, label: _engine.isPlaying ? s.pauseLabel : s.play,
                  icon: _engine.isPlaying ? Icons.pause : Icons.play_arrow,
                  focusNode: _first, style: TvButtonStyle.primary,
                  onPressed: _engine.togglePlay),
                TvButton(
                  compact: true, label: '-10s', icon: Icons.replay_10, onPressed: () => _engine.seekBy(-10000)),
                TvButton(
                  compact: true, label: '+10s', icon: Icons.forward_10, onPressed: () => _engine.seekBy(10000)),
              ],
              TvButton(
                compact: true, label: s.subtitlesOnOff(subtitled), icon: Icons.subtitles, selected: subtitled,
                focusNode: _party.canControl ? null : _first,
                onPressed: _session.toggleSubtitle),
              TvButton(
                compact: true, label: s.chatOnOff(_chatting), icon: Icons.chat_bubble_outline,
                selected: _chatting,
                onPressed: () => setState(() => _chatting = !_chatting)),
              TvButton(
                compact: true, label: s.leaveRoom, icon: Icons.logout, onPressed: _leave),
            ]),
          ])));
  }

  Widget _message(String text) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
      Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
      Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
        if (_party.state != PartyState.ended)
          TvButton(
            label: S.current.retry, icon: Icons.refresh,
            onPressed: _party.state == PartyState.failed ? _party.join : _session.retry),
        TvButton(
          label: S.current.back, autofocus: true, style: TvButtonStyle.primary,
          onPressed: () => Navigator.of(context).removeRoute(ModalRoute.of(context)!)),
      ]),
    ]));
}

/// What others write: new messages for a moment, the last ones on demand.
class _TvPartyChat extends StatefulWidget {
  const _TvPartyChat(this.talk, this.room, {required this.showAll});
  final PartyTalk talk;
  final PartyRoom room;
  final bool showAll;

  @override
  State<_TvPartyChat> createState() => _TvPartyChatState();
}

class _TvPartyChatState extends State<_TvPartyChat> {
  static const _stays = Duration(seconds: 8), _atOnce = 4;
  final _seen = <String>{};
  final _fresh = <String, Timer>{};

  @override
  void initState() {
    super.initState();
    _seen.addAll(widget.talk.messages.map((m) => m.key));
    widget.talk.addListener(_onTalk);
  }

  @override
  void dispose() {
    widget.talk.removeListener(_onTalk);
    for (final timer in _fresh.values) {
      timer.cancel();
    }
    super.dispose();
  }

  void _onTalk() {
    setState(() {
      for (final m in widget.talk.messages) {
        if (!_seen.add(m.key)) continue;
        _fresh[m.key] = Timer(_stays, () => setState(() => _fresh.remove(m.key)));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final messages = [
      for (final m in widget.talk.messages)
        if (widget.showAll || _fresh.containsKey(m.key)) m,
    ];
    if (messages.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topRight,
      child: Container(
        width: 300,
        margin: const EdgeInsets.all(28),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black87, borderRadius: BorderRadius.circular(8)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final m in messages.skip(messages.length - _atOnce < 0 ? 0 : messages.length - _atOnce))
            PartyMessageView(m,
              byHost: m.author.id.isNotEmpty && m.author.id == widget.room.hostId, lines: 3),
        ])));
  }
}
