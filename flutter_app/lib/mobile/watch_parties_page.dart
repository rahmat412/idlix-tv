import 'package:material_ui/material_ui.dart';

import '../core/models/watch_party.dart';
import '../core/net/api_client.dart';
import '../core/repository/watch_parties.dart';
import '../core/store/auth_session_store.dart';
import '../features/party_lobby.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/party_card.dart';
import 'account_page.dart';
import 'card_row.dart';
import 'media_widgets.dart';
import 'watch_party_page.dart';

class WatchPartiesButton extends StatelessWidget {
  const WatchPartiesButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: S.current.watchParty,
    onPressed: () => Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute<void>(builder: (_) => const WatchPartiesPage())),
    icon: const Icon(Icons.groups));
}

/// The rooms that can be joined, and the one this account opened.
class WatchPartiesPage extends StatefulWidget {
  const WatchPartiesPage({super.key});

  @override
  State<WatchPartiesPage> createState() => _WatchPartiesPageState();
}

class _WatchPartiesPageState extends State<WatchPartiesPage> {
  final _lobby = PartyLobby();

  @override
  void initState() {
    super.initState();
    _lobby.load();
  }

  @override
  void dispose() {
    _lobby.dispose();
    super.dispose();
  }

  void _tell(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _join(String id, [PartyRoom? room]) async {
    if (room != null && room.isScheduled) return _tell(S.current.startsAt(room.startsAt!));
    if (room != null && room.isFull && !room.isHost) return _tell(S.current.roomFull);
    if (!await signedInForParty(context) || !mounted) return;
    await Navigator.push(context, WatchPartyPage.route(id, room: room));
    if (mounted) await _lobby.load();
  }

  Future<void> _joinWithLink() async {
    final id = await showDialog<String>(context: context, builder: (_) => const _LinkDialog());
    if (id != null && mounted) await _join(id);
  }

  Future<void> _end(PartyRoom room) async {
    if (!await _lobby.end(room) && mounted) _tell(S.current.roomNotEnded);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return Scaffold(
      appBar: AppBar(title: Text(s.watchParty), actions: [
        if (isWide(context))
          TextButton.icon(
            onPressed: _joinWithLink, icon: const Icon(Icons.link), label: Text(s.joinWithLink))
        else
          IconButton(
            tooltip: s.joinWithLink, onPressed: _joinWithLink, icon: const Icon(Icons.link)),
        const SizedBox(width: 8),
      ]),
      body: ListenableBuilder(listenable: _lobby, builder: (_, _) => _list(s)));
  }

  Widget _list(S s) {
    if (_lobby.isEmpty) {
      if (_lobby.loading) return const Spinner();
      return MessageView(
        icon: Icons.groups, title: _lobby.failed ? s.roomsNotLoaded : s.noRooms,
        actions: [FilledButton(onPressed: _lobby.load, child: Text(s.retry))]);
    }
    final margin = homeMargin(context);
    return RefreshIndicator(
      onRefresh: _lobby.load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_lobby.own case final own?) ...[
            SliverToBoxAdapter(child: RowTitle(s.yourRoom, margin: margin)),
            SliverToBoxAdapter(child: _own(own, margin)),
          ],
          if (_lobby.live.isNotEmpty) ..._rooms(s.liveNow, _lobby.live, margin),
          if (_lobby.hasMore) SliverToBoxAdapter(child: _more()),
          if (_lobby.scheduled.isNotEmpty)
            ..._rooms(s.startingSoon, _lobby.scheduled, margin),
          SliverToBoxAdapter(
            child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
        ]));
  }

  Widget _more() => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Center(
      child: OutlinedButton(
        onPressed: _lobby.loading ? null : _lobby.loadMore, child: Text(S.current.showMore))));

  List<Widget> _rooms(String title, List<PartyRoom> rooms, double margin) => [
    SliverToBoxAdapter(child: RowTitle(title, margin: margin)),
    SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: margin),
      sliver: SliverLayoutBuilder(builder: (context, box) {
        const gap = 12.0;
        final columns = (box.crossAxisExtent / 250).floor().clamp(2, 6);
        final width = (box.crossAxisExtent - gap * (columns - 1)) / columns;
        return SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns, crossAxisSpacing: gap, mainAxisSpacing: 16,
            mainAxisExtent: width * 9 / 16 + PartyCard.textHeight(context)),
          itemCount: rooms.length,
          itemBuilder: (_, i) => InkWell(
            key: ValueKey(rooms[i].id),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _join(rooms[i].id, rooms[i]),
            child: PartyCard(rooms[i])));
      })),
  ];

  Widget _own(PartyRoom room, double margin) => Padding(
    padding: EdgeInsets.symmetric(horizontal: margin),
    child: Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              Text(partyTitle(room),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              Text([
                room.isPrivate ? S.current.privateRoom : S.current.publicRoom,
                S.current.watchingOf(room.people, room.capacity),
              ].join(' • '), style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 4),
              Wrap(spacing: 10, runSpacing: 8, children: [
                FilledButton(
                  onPressed: () => _join(room.id, room), child: Text(S.current.resume)),
                OutlinedButton(
                  onPressed: () => _end(room), child: Text(S.current.endRoom)),
              ]),
            ]))))));
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog();
  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _text = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final id = PartyRoom.idIn(_text.text);
    id == null ? setState(() => _invalid = true) : Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(S.current.joinWithLink),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.url,
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        hintText: S.current.roomLinkHint,
        errorText: _invalid ? S.current.roomLinkInvalid : null)),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(S.current.cancel)),
      FilledButton(onPressed: _submit, child: Text(S.current.join)),
    ]);
}

/// Rooms are for accounts only; offers to sign in when there is none.
Future<bool> signedInForParty(BuildContext context) async {
  if (AuthSessionStore.instance.isAuthenticated) return true;
  final s = S.current;
  final signIn = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(s.watchParty),
      content: Text(s.signInForParty),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.accountSignInBtn)),
      ]));
  if (signIn != true || !context.mounted) return false;
  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AccountPage()));
  return AuthSessionStore.instance.isAuthenticated;
}

/// Asks who may join, opens a room and goes there.
Future<void> openWatchParty(
  BuildContext context, {required String contentType, required String contentId,
}) async {
  if (!await signedInForParty(context) || !context.mounted) return;
  final s = S.current;
  final isPrivate = await showDialog<bool>(
    context: context, builder: (_) => const _OpenRoomDialog());
  if (isPrivate == null || !context.mounted) return;
  try {
    final (room, seat) = await WatchPartiesApi.instance.create(
      contentType: contentType, contentId: contentId, isPrivate: isPrivate);
    if (!context.mounted) return;
    await Navigator.push(context, WatchPartyPage.route(room.id, room: room, seat: seat));
  } catch (e) {
    debugPrint('Room not opened: ${e.runtimeType}');
    if (!context.mounted) return;
    final open = e is HttpStatusException && e.status == 409;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(open ? s.openRoomFirst : s.roomNotOpened)));
  }
}

class _OpenRoomDialog extends StatefulWidget {
  const _OpenRoomDialog();
  @override
  State<_OpenRoomDialog> createState() => _OpenRoomDialogState();
}

class _OpenRoomDialogState extends State<_OpenRoomDialog> {
  bool _private = true;

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return AlertDialog(
      title: Text(s.watchTogether),
      contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
      content: RadioGroup<bool>(
        groupValue: _private,
        onChanged: (v) => setState(() => _private = v!),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          RadioListTile(
            value: true, title: Text(s.privateRoom), subtitle: Text(s.privateRoomDesc)),
          RadioListTile(
            value: false, title: Text(s.publicRoom), subtitle: Text(s.publicRoomDesc)),
        ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, _private), child: Text(s.openRoom)),
      ]);
  }
}
