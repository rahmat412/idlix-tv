import 'package:material_ui/material_ui.dart';

import '../core/models/watch_party.dart';
import '../core/store/auth_session_store.dart';
import '../features/party_lobby.dart';
import '../l10n/strings.dart';
import '../mobile/media_widgets.dart' show Spinner;
import '../ui/app_colors.dart';
import '../ui/party_card.dart';
import 'tv_account_page.dart';
import 'tv_watch_party_page.dart';
import 'tv_widgets.dart';

/// The rooms that are open now. Opening one is left to phones and computers,
/// where its link can be shared.
class TvWatchPartiesPage extends StatefulWidget {
  const TvWatchPartiesPage({super.key});

  @override
  State<TvWatchPartiesPage> createState() => _TvWatchPartiesPageState();
}

class _TvWatchPartiesPageState extends State<TvWatchPartiesPage> {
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

  Future<void> _join(PartyRoom room) async {
    final s = S.current;
    if (!AuthSessionStore.instance.isAuthenticated) {
      final signIn = await showTvDialog<bool>(context,
        title: s.watchParty, message: s.signInForParty,
        actions: [(s.cancel, false), (s.accountSignInBtn, true)]);
      if (signIn != true || !mounted) return;
      await _push(const Scaffold(body: TvAccountPage()));
      return;
    }
    if (room.isFull && !room.isHost) {
      await showTvDialog<bool>(context,
        title: room.title, message: s.roomFull, actions: [(s.back, true)]);
      return;
    }
    await _push(TvWatchPartyPage(room));
    if (mounted) await _lobby.load();
  }

  Future<void> _push(Widget page) => Navigator.of(context, rootNavigator: true)
      .push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 4),
        child: Text(S.current.watchParty,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
      Expanded(child: ListenableBuilder(listenable: _lobby, builder: (_, _) => _rooms())),
    ]);

  Widget _rooms() {
    final s = S.current;
    final rooms = [?_lobby.own, ..._lobby.live];
    if (rooms.isEmpty) {
      if (_lobby.loading) return const Spinner();
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
          Text(_lobby.failed ? s.roomsNotLoaded : s.noRooms,
            style: const TextStyle(fontSize: 14, color: AppColors.textMuted)),
          TvButton(label: s.retry, icon: Icons.refresh, onPressed: _lobby.load),
        ]));
    }
    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(28, 12, 28, 16),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 230, mainAxisExtent: 200, crossAxisSpacing: 14,
            mainAxisSpacing: 14),
          itemCount: rooms.length,
          itemBuilder: (_, i) => TvCard(
            key: ValueKey(rooms[i].id),
            onPressed: () => _join(rooms[i]),
            child: Padding(
              padding: const EdgeInsets.all(8), child: PartyCard(rooms[i]))))),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
        sliver: SliverToBoxAdapter(
          child: Row(spacing: 12, children: [
            if (_lobby.hasMore)
              TvButton(
                label: _lobby.loading ? s.loading : s.showMore, compact: true,
                onPressed: _lobby.loadMore),
            TvButton(
              label: s.refreshRooms, icon: Icons.refresh, compact: true,
              onPressed: _lobby.load),
          ]))),
    ]);
  }
}
