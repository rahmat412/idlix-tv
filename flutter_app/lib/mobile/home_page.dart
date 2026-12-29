import 'package:material_ui/material_ui.dart';

import '../core/repository/my_list.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/store/watch_history_store.dart';
import '../features/feed_rows.dart';
import '../features/home_feed.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/saved_titles_look.dart';
import 'account_page.dart';
import 'card_row.dart';
import 'hero_pager.dart';
import 'media_widgets.dart';
import 'notifications_page.dart';
import 'settings_page.dart';
import 'watch_parties_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onOpenDownloads, this.feed});
  final VoidCallback onOpenDownloads;
  final HomeFeed? feed;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final _feed = widget.feed ??
      HomeFeed(mobileHomeRows(), site: SiteHome.load);

  @override
  void initState() {
    super.initState();
    _feed.load();
  }

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  List<Widget> get _errorActions => [
    FilledButton.icon(
      onPressed: _feed.load, icon: const Icon(Icons.refresh), label: Text(S.current.retry)),
    OutlinedButton.icon(
      onPressed: widget.onOpenDownloads,
      icon: const Icon(Icons.download),
      label: Text(S.current.openOfflineDownloads)),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(
      [_feed, WatchHistoryStore.instance, MyList.instance, Favourites.instance]),
    builder: (context, _) {
      final s = S.current;
      final history = WatchHistoryStore.instance.unfinished;
      final lists = [
        for (final list in [MyList.instance, Favourites.instance]) if (list.value.isNotEmpty) list,
      ];
      final nothingSaved = history.isEmpty && lists.isEmpty;
      final waiting = _feed.isEmpty && _feed.loading;
      final banner = _feed.banner;
      final margin = homeMargin(context);
      // The side menu holds what is in the header.
      final header = isWide(context)
          ? const SizedBox.shrink()
          : const SafeArea(bottom: false, child: HomeHeader());
      return RefreshIndicator(
        color: AppColors.red,
        onRefresh: () => Future.wait([
          _feed.load(),
          WatchHistorySync.instance.refresh(force: true),
          MyList.instance.refresh(force: true),
          Favourites.instance.refresh(force: true),
        ]),
        child: _feed.isEmpty && !_feed.loading && nothingSaved
            ? Column(children: [
                header,
                Expanded(
                  child: MessageView(
                    title: s.unableToConnect, detail: _feed.error, actions: _errorActions)),
              ])
            : ListView(padding: EdgeInsets.zero, children: [
                header,
                if (banner.isNotEmpty)
                  HeroPager(banner)
                else if (waiting)
                  const HeroPlaceholder(),
                if (history.isNotEmpty) ...[
                  RowTitle(s.continueWatching, margin: margin),
                  CardRow(
                    count: history.length, width: 160, wideWidth: 230, margin: margin,
                    height: (width) =>
                        width * 9 / 16 + 2 + MediaQuery.textScalerOf(context).scale(38),
                    builder: (i, width) => HistoryCard(history[i], width: width)),
                ],
                for (final list in lists) PosterRow(list.title, list.value, margin: margin),
                if (waiting)
                  for (final row in _feed.expected)
                    PosterRow(row.title, null, ranked: row.ranked, margin: margin)
                else if (_feed.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Card(
                      child: MessageView(
                        title: _feed.error ?? s.failedLoadRecommendations,
                        actions: _errorActions))),
                for (final row in _feed.content)
                  if (row.tiles.isNotEmpty)
                    TileRow(row.title, row.tiles, margin: margin)
                  else
                    PosterRow(row.title, row.items,
                      ranked: row.ranked, more: row.more, margin: margin),
                const SizedBox(height: 24),
              ]),
      );
    },
  );
}

class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
    child: Row(children: [
      Image.asset('assets/logo.png', height: 28, semanticLabel: S.current.appName),
      const Spacer(),
      const WatchPartiesButton(),
      const NotificationsButton(),
      const AccountButton(),
      const SettingsButton(),
    ]),
  );
}

class AccountButton extends StatelessWidget {
  const AccountButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: S.current.account,
    onPressed: () => Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute<void>(builder: (_) => const AccountPage())),
    icon: const Icon(Icons.person));
}

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: S.current.settings,
    onPressed: () => Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
    icon: const Icon(Icons.settings));
}
