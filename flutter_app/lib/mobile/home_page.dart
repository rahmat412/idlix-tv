import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/repository/my_list.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/store/watch_history_store.dart';
import '../core/util/text.dart';
import '../features/feed_rows.dart';
import '../features/home_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import 'account_page.dart';
import 'detail_controller.dart';
import 'media_widgets.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onOpenDownloads, this.feed});
  final VoidCallback onOpenDownloads;
  final HomeFeed? feed;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final _feed = widget.feed ?? HomeFeed(mobileHomeRows());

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
    listenable: Listenable.merge([_feed, WatchHistoryStore.instance, MyList.instance]),
    builder: (context, _) {
      final s = S.current;
      final history = WatchHistoryStore.instance.unfinished;
      final myList = MyList.instance.value;
      final nothingSaved = history.isEmpty && myList.isEmpty;
      final hero = _feed.content.where((r) => !r.$1.series).firstOrNull?.$2.take(5).toList();
      if (_feed.isEmpty && _feed.loading && nothingSaved) return const Spinner();
      return RefreshIndicator(
        color: AppColors.red,
        onRefresh: () => Future.wait([
          _feed.load(),
          WatchHistorySync.instance.refresh(force: true),
          MyList.instance.refresh(force: true),
        ]),
        child: _feed.isEmpty && !_feed.loading && nothingSaved
            ? Column(children: [
                const SafeArea(bottom: false, child: HomeHeader()),
                Expanded(
                  child: MessageView(
                    title: s.unableToConnect, detail: _feed.error, actions: _errorActions)),
              ])
            : ListView(padding: EdgeInsets.zero, children: [
                const SafeArea(bottom: false, child: HomeHeader()),
                if (hero != null) HeroPager(hero),
                if (history.isNotEmpty) ...[
                  RowTitle(s.continueWatching),
                  SizedBox(
                    height: 92 + MediaQuery.textScalerOf(context).scale(38),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: history.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => HistoryCard(history[i], width: 160)),
                  ),
                ],
                if (myList.isNotEmpty) PosterRow(s.myList, myList),
                if (_feed.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: _feed.loading
                        ? const Spinner()
                        : Card(
                            child: MessageView(
                              title: _feed.error ?? s.failedLoadRecommendations,
                              actions: _errorActions))),
                for (final (row, items) in _feed.content) PosterRow(row.title, items),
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

class HeroPager extends StatefulWidget {
  const HeroPager(this.items, {super.key});
  final List<MediaItem> items;

  @override
  State<HeroPager> createState() => _HeroPagerState();
}

class _HeroPagerState extends State<HeroPager> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    // A refresh can return fewer titles than the page being shown.
    final current = _page.clamp(0, widget.items.length - 1);
    return SizedBox(
      height: 400,
      child: Stack(children: [
        PageView.builder(
          itemCount: widget.items.length,
          onPageChanged: (p) => setState(() => _page = p),
          itemBuilder: (_, i) => _slide(widget.items[i])),
        if (widget.items.length > 1)
          Positioned(
            bottom: 8, left: 0, right: 0,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 6, children: [
              for (var i = 0; i < widget.items.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: i == current ? 16 : 6, height: 6,
                  decoration: BoxDecoration(
                    color: i == current ? AppColors.red : Colors.white38,
                    borderRadius: BorderRadius.circular(3))),
            ])),
      ]),
    );
  }

  Widget _slide(MediaItem m) {
    void open() => openDetail(context, DetailArgs.media(m));
    final genres = m.genres.map((g) => g.name).join(' • ');
    return GestureDetector(
      onTap: open,
      child: Stack(fit: StackFit.expand, children: [
        NetImage(m.backdropUrl.orNull ?? m.posterUrl),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              stops: [0, 0.25, 0.5, 0.8, 1],
              colors: [
                Color(0xB30E0E12), Colors.transparent, Colors.transparent,
                Color(0xD90E0E12), AppColors.background,
              ]))),
        Positioned(
          left: 16, right: 16, bottom: 28,
          child: Column(spacing: 8, children: [
            Text(m.title, maxLines: 2, textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            if (genres.isNotEmpty)
              Text(genres, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 12, children: [
              FilledButton.icon(
                onPressed: open, icon: const Icon(Icons.play_arrow), label: Text(S.current.play)),
              OutlinedButton.icon(
                onPressed: open, icon: const Icon(Icons.info_outline), label: Text(S.current.info)),
            ]),
          ])),
      ]),
    );
  }
}
