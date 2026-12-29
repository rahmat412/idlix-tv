import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/models/watch_party.dart';
import '../core/repository/watch_parties.dart';
import '../l10n/strings.dart';
import '../playback/playback_session.dart';
import '../playback/player_engine.dart';
import '../playback/watch_party.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/party_card.dart';
import 'card_row.dart';
import 'media_widgets.dart';
import 'party_panel.dart';
import 'player_sheets.dart';
import 'player_view.dart';
import 'position_editor_layer.dart';

/// A room: its video, with who is there below it or beside it.
class WatchPartyPage extends StatefulWidget {
  const WatchPartyPage(this.roomId, {
    super.key, this.room, this.seat, this.sources, this.api});
  final String roomId;
  final PartyRoom? room;

  /// Comes with a room that was opened just now.
  final String? seat;

  /// Injected by tests.
  final PlaybackSources? sources;
  final WatchPartiesApi? api;

  static Route<void> route(String id, {PartyRoom? room, String? seat}) =>
      MaterialPageRoute(builder: (_) => WatchPartyPage(id, room: room, seat: seat));

  @override
  State<WatchPartyPage> createState() => _WatchPartyPageState();
}

enum _Leaving { stay, leave, end }

class _WatchPartyPageState extends State<WatchPartyPage> {
  late final _session = PlaybackSession(sources: widget.sources);
  late final _engine = PlayerEngine(_session, together: true);
  late final _party = WatchParty(widget.roomId, _engine,
    room: widget.room, seat: widget.seat, api: widget.api);
  final _playerKey = GlobalKey<MobilePlayerViewState>();
  final _draft = TextEditingController();
  bool _fullscreen = false, _editingPosition = false, _chatShown = true;

  @override
  void initState() {
    super.initState();
    _party.join();
  }

  @override
  void dispose() {
    if (_fullscreen) exitFullscreen();
    _party.dispose();
    _engine.dispose();
    _session.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _setFullscreen(bool v) {
    if (v == _fullscreen) return;
    v ? enterFullscreen() : exitFullscreen();
    _engine.setFullscreen(v);
    setState(() => _fullscreen = v);
  }

  /// Below the video it takes no space from it.
  bool get _canHideChat => !_fullscreen && isWide(context);
  void _toggleChat() => setState(() => _chatShown = !_chatShown);

  bool get _isOpen =>
      _party.state == PartyState.live || _party.state == PartyState.reconnecting;

  Future<void> _back() async {
    if (_editingPosition) return;
    if (_fullscreen) return _setFullscreen(false);
    if (_isOpen && (_party.room?.isHost ?? false)) {
      switch (await _askHost()) {
        case _Leaving.stay: return;
        case _Leaving.end: if (!await _end()) return;
        case _Leaving.leave:
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<_Leaving> _askHost() async {
    final s = S.current;
    return await showDialog<_Leaving>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.leaveRoomTitle),
        content: Text(s.leaveRoomMessage),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(c, _Leaving.end),
            child: Text(s.endRoom, style: const TextStyle(color: AppColors.red))),
          FilledButton(
            onPressed: () => Navigator.pop(c, _Leaving.leave), child: Text(s.leaveRoom)),
        ])) ?? _Leaving.stay;
  }

  Future<bool> _end() async {
    try {
      await _party.endForAll();
      return true;
    } catch (e) {
      debugPrint('Room not ended: ${e.runtimeType}');
      if (mounted) _tell(S.current.roomNotEnded);
      return false;
    }
  }

  void _tell(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _invite(PartyRoom room) async {
    if (usesMouse) {
      await Clipboard.setData(ClipboardData(text: room.link));
      if (mounted) _tell(S.current.linkCopied);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(ShareParams(
      text: S.current.partyInvite(room.title, room.link),
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final typing = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<EditableText>() != null;
    final player = _playerKey.currentState;
    if (typing || player == null || _session.isIdle || _editingPosition) return KeyEventResult.ignored;
    final keys = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.space): player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => player.seek(-10),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => player.seek(10),
      const SingleActivator(LogicalKeyboardKey.keyM): player.toggleMute,
      const SingleActivator(LogicalKeyboardKey.keyF): () => _setFullscreen(!_fullscreen),
      if (_canHideChat) const SingleActivator(LogicalKeyboardKey.keyC): _toggleChat,
      if (_fullscreen)
        const SingleActivator(LogicalKeyboardKey.escape): () => _setFullscreen(false),
    };
    for (final MapEntry(key: key, value: act) in keys.entries) {
      if (!key.accepts(event, HardwareKeyboard.instance)) continue;
      act();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_party, _session]),
    builder: (context, _) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Focus(
        autofocus: true, onKeyEvent: _onKey, child: Scaffold(body: _page()))));

  Widget _page() {
    final video = _video();
    if (_fullscreen) {
      return Stack(fit: StackFit.expand, children: [
        video,
        if (_editingPosition)
          PositionEditorLayer(onClose: () => setState(() => _editingPosition = false)),
      ]);
    }
    if (isWide(context)) {
      return Row(children: [
        Expanded(child: video),
        if (_chatShown || !_isOpen)
          SizedBox(width: 320, child: SafeArea(left: false, child: _panel())),
      ]);
    }
    final window = MediaQuery.sizeOf(context);
    return Column(children: [
      ColoredBox(
        color: Colors.black,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            width: double.infinity,
            height: math.min(window.width * 9 / 16, window.height * 0.6),
            child: video))),
      Expanded(child: _panel()),
    ]);
  }

  Widget _video() {
    final room = _party.room;
    if (_session.isIdle) return _beforeVideo(room);
    return Stack(fit: StackFit.expand, children: [
      MobilePlayerView(
        key: _playerKey,
        engine: _engine,
        fullscreen: _fullscreen,
        fillsWindow: _fullscreen,
        onToggleFullscreen: () => _setFullscreen(!_fullscreen),
        onBack: _back,
        onPlayIdle: () {},
        chatShown: _chatShown,
        onToggleChat: _canHideChat ? _toggleChat : null,
        onEditPosition: () {
          _setFullscreen(true);
          setState(() => _editingPosition = true);
        },
        previewImage: room?.backdropUrl,
        title: room?.title ?? '',
        subtitle: _session.target?.episodeTitle),
      if (_engine.isReady && _notice != null)
        IgnorePointer(
          child: Align(
            alignment: const Alignment(0, 0.55),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black87, borderRadius: BorderRadius.circular(20)),
              child: Text(_notice!, style: const TextStyle(fontWeight: FontWeight.w600))))),
    ]);
  }

  /// What a viewer has to know while the video stands still.
  String? get _notice => _party.state == PartyState.reconnecting
      ? S.current.reconnecting
      : _party.waitsForHost
      ? S.current.waitingForHost
      : null;

  Widget _beforeVideo(PartyRoom? room) => ColoredBox(
    color: Colors.black,
    child: Stack(fit: StackFit.expand, children: [
      Opacity(opacity: 0.3, child: NetImage(room?.backdropUrl)),
      if (_party.state == PartyState.joining) const Spinner(),
      Align(
        alignment: Alignment.topLeft,
        child: SafeArea(
          child: IconButton(
            tooltip: S.current.back, onPressed: _back, icon: const Icon(Icons.arrow_back)))),
    ]));

  Widget _panel() {
    final s = S.current, room = _party.room;
    switch (_party.state) {
      case PartyState.ended:
        return MessageView(icon: Icons.groups, title: s.roomEnded, actions: [
          FilledButton(onPressed: _back, child: Text(s.back)),
        ]);
      case PartyState.failed:
        return MessageView(icon: Icons.groups, title: s.roomNotJoined, actions: [
          FilledButton(onPressed: _party.join, child: Text(s.retry)),
        ]);
      case PartyState.joining || PartyState.live || PartyState.reconnecting:
    }
    const muted = TextStyle(fontSize: 13, color: AppColors.textMuted);
    // The keyboard leaves room for little more than the chat.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(children: [
      if (!typing)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 4, 4),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(room == null ? s.joiningRoom : partyTitle(room),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  if (room != null)
                    Text([
                      room.isHost ? s.youHost : s.hostedBy(room.host),
                      room.isPrivate ? s.privateRoom : s.publicRoom,
                    ].join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                ])),
            if (room != null)
              IconButton(
                tooltip: s.inviteOthers, onPressed: () => _invite(room),
                icon: const Icon(Icons.person_add_alt)),
            IconButton(
              tooltip: s.leaveRoom, onPressed: _back, icon: const Icon(Icons.logout)),
          ])),
      Expanded(
        key: const ValueKey('talk'),
        child: PartyPanel(_party.talk,
          room: room, draft: _draft, showTabs: !typing,
          note: _party.canControl
              ? s.othersFollow
              : room?.hostPresent ?? true ? s.hostControls : s.hostAway)),
    ]);
  }
}
