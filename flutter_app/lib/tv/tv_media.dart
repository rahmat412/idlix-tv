import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/models/watch_history_item.dart';
import '../core/repository/my_list.dart';
import '../core/util/text.dart';
import '../features/home_feed.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../mobile/detail_controller.dart' show DetailArgs;
import '../mobile/media_widgets.dart' show historySubtitle;
import '../playback/playback_session.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/placeholders.dart';
import '../ui/ranked.dart';
import '../ui/tile_art.dart';
import '../ui/title_logo.dart';
import 'tv_detail_page.dart';
import 'tv_listing_page.dart';
import 'tv_player_page.dart';
import 'tv_widgets.dart';

void openTvDetail(BuildContext context, MediaItem m) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      builder: (_) => TvDetailPage(DetailArgs.media(m))));

Future<void> openTvPlayer(BuildContext context, PlaybackTarget target) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      builder: (_) => TvPlayerPage(target)));

PlaybackTarget historyTarget(WatchHistoryItem i) => PlaybackTarget(
  contentId: i.contentId, contentType: i.contentType,
  title: i.episodeTitle.isBlank ? i.title : '${i.title} - ${i.episodeTitle}',
  historyTitle: i.title, episodeTitle: i.episodeTitle, slug: i.slug,
  posterUrl: i.posterUrl, backdropUrl: i.backdropUrl,
  season: i.seasonNumber, episode: i.episodeNumber);

const _scrim = DecoratedBox(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.center, end: Alignment.bottomCenter,
      colors: [Colors.transparent, Color(0xEE141414)])));

class TvMyListButton extends StatelessWidget {
  const TvMyListButton(this.item, {super.key, this.autofocus = false});
  final MediaItem item;
  final bool autofocus;

  Future<void> _toggle(BuildContext context) async {
    final failure = await MyList.instance.toggle(item);
    if (failure == null || !context.mounted) return;
    final s = S.current;
    await showTvDialog<void>(context,
      title: s.myListNotChangedTitle, message: s.myListNotChanged(failure.limit),
      actions: [(s.back, null)]);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: MyList.instance,
    builder: (context, _, _) {
      final listed = MyList.instance.contains(item);
      return TvButton(
        label: listed ? S.current.inMyList : S.current.myList,
        icon: listed ? Icons.check : Icons.add,
        autofocus: autofocus, onPressed: () => _toggle(context));
    });
}

class TvPosterCard extends StatelessWidget {
  const TvPosterCard(this.item, {
    super.key, this.width = 135, this.height = 200, this.showType = false, this.focusNode,
    this.autofocus = false, this.onLeave,
  });
  final MediaItem item;

  /// Called before the title opens.
  final VoidCallback? onLeave;
  final double? width, height;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Without a quality badge, says whether this is a film or a series.
  final bool showType;

  String? get _badge => item.badge ??
      (!showType ? null : item.isSeries ? 'SERIES' : 'MOVIE');

  @override
  Widget build(BuildContext context) => TvCard(
    width: width, height: height, focusNode: focusNode, autofocus: autofocus,
    onPressed: () {
      onLeave?.call();
      openTvDetail(context, item);
    },
    child: Stack(fit: StackFit.expand, children: [
      NetImage(item.posterUrl),
      _scrim,
      if (_badge case final badge?)
        Positioned(
          top: 6, right: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.red, borderRadius: BorderRadius.circular(4)),
            child: Text(badge,
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)))),
      Positioned(
        left: 8, right: 8, bottom: 8,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
          Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          if (item.rating != 'N/A')
            Row(spacing: 3, children: [
              const Icon(Icons.star, size: 11, color: AppColors.gold),
              Text(item.rating,
                style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
            ]),
        ])),
    ]));
}

class TvHistoryCard extends StatelessWidget {
  const TvHistoryCard(this.item, {super.key, this.width = 220, this.height = 135});
  final WatchHistoryItem item;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final subtitle = historySubtitle(item);
    return TvCard(
      width: width, height: height,
      onPressed: () => openTvPlayer(context, historyTarget(item)),
      child: Stack(fit: StackFit.expand, children: [
        NetImage(item.thumbnailUrl),
        _scrim,
        const Center(child: Icon(Icons.play_circle, size: 34, color: Colors.white70)),
        Positioned(
          left: 10, right: 10, bottom: 10,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            if (subtitle.isNotEmpty)
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
          ])),
        Align(
          alignment: Alignment.bottomCenter,
          child: LinearProgressIndicator(
            value: item.progress, minHeight: 4,
            color: AppColors.red, backgroundColor: Colors.white24)),
      ]));
  }
}

class TvRow extends StatelessWidget {
  const TvRow({super.key, required this.title, required this.height, required this.children});
  final String title;
  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 6),
        child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
      SizedBox(
        height: height,
        // Left and right stay inside the row until its end.
        child: FocusTraversalGroup(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            itemCount: children.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, i) => Center(child: children[i])))),
    ]);
}

class TvHero extends StatelessWidget {
  const TvHero(this.item, {super.key});
  final MediaItem item;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 360,
    child: Stack(fit: StackFit.expand, children: [
      NetImage(item.backdropUrl.orNull ?? item.posterUrl, alignment: Alignment.topCenter),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xF2141414), Color(0x99141414), Colors.transparent]))),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Colors.transparent, Color(0x80141414), AppColors.tvBackground]))),
      Positioned(
        left: 24, bottom: 20, width: 560,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          TitleLogo(item.title, item.logoUrl, width: 320, height: 110, fontSize: 28),
          Row(spacing: 10, children: [
            if (item.rating != 'N/A') ...[
              const Icon(Icons.star, size: 15, color: AppColors.gold),
              Text('${item.rating} / 10', style: const TextStyle(fontSize: 12)),
            ],
            if (item.year.isNotEmpty)
              Text(item.year,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            if (item.quality.isNotBlank)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.red, borderRadius: BorderRadius.circular(3)),
                child: Text(item.quality!,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
          ]),
          if (item.overview.isNotBlank)
            Text(item.overview!, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.textMuted)),
          Row(spacing: 12, children: [
            TvButton(
              label: S.current.play, icon: Icons.play_arrow,
              style: TvButtonStyle.light, autofocus: true,
              onPressed: () => item.isSeries
                  ? openTvDetail(context, item)
                  : openTvPlayer(context, PlaybackTarget(
                      contentId: item.id, contentType: 'movie', title: item.title,
                      slug: item.slug, posterUrl: item.posterUrl,
                      backdropUrl: item.backdropUrl))),
            TvMyListButton(item),
            TvButton(
              label: S.current.moreInfo, icon: Icons.info_outline,
              onPressed: () => openTvDetail(context, item)),
          ]),
        ])),
    ]));
}

class _Placeholders extends StatelessWidget {
  const _Placeholders(this.rows);
  final List<FeedRow> rows;

  @override
  Widget build(BuildContext context) => Semantics(
    label: S.current.loading,
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const SizedBox(
          height: 360,
          child: Pulse(
            child: Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  Bone(width: 320, height: 80),
                  Bone(width: 520, height: 12),
                  Bone(width: 440, height: 12),
                  Row(spacing: 12, children: [
                    Bone(width: 100, height: 40),
                    Bone(width: 120, height: 40),
                  ]),
                ])))),
        for (final row in rows)
          TvRow(title: row.title, height: 212, children: [
            for (var i = 1; i <= 10; i++)
              if (row.ranked)
                Ranked(i, posterHeight: 200, child: _card)
              else
                _card,
          ]),
      ]));

  static const _card = Pulse(child: Bone(width: 135, height: 200));
}

/// Hero plus rows: Home, Movies and Series.
class TvFeedPage extends StatefulWidget {
  const TvFeedPage(this.rows, {super.key, this.feed, this.site, this.history, this.myList});
  final List<FeedRow> rows;
  final HomeFeed? feed;
  final Future<SiteHome> Function()? site;

  /// Shown under the hero on Home.
  final ValueNotifier<List<WatchHistoryItem>>? history;
  final ValueNotifier<List<MediaItem>>? myList;

  @override
  State<TvFeedPage> createState() => _TvFeedPageState();
}

class _TvFeedPageState extends State<TvFeedPage> {
  Widget _seeAll(Listing more) => TvCard(
    width: 135, height: 200,
    onPressed: () => openTvListing(context, more),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
      const Icon(Icons.arrow_forward, size: 28),
      Text(S.current.seeAll,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ]));

  late final _feed = widget.feed ?? HomeFeed(widget.rows, site: widget.site);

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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_feed, widget.history, widget.myList]),
    builder: (context, _) {
      final s = S.current;
      if (_feed.isEmpty && _feed.loading) {
        return TvLoading(child: _Placeholders(_feed.expected.take(2).toList()));
      }
      final history = [
        for (final i in widget.history?.value ?? const <WatchHistoryItem>[]) if (i.isUnfinished) i,
      ];
      final myList = widget.myList?.value ?? const <MediaItem>[];
      return ListView(
        padding: const EdgeInsets.only(bottom: 32),
        // Rows above and below must exist for the D-pad to reach them.
        scrollCacheExtent: const ScrollCacheExtent.pixels(900),
        children: [
          if (_feed.isEmpty)
            Padding(
              padding: const EdgeInsets.all(48),
              child: Column(spacing: 16, children: [
                Text(_feed.error ?? s.failedLoadRecommendations),
                TvButton(
                  label: s.retry, icon: Icons.refresh, autofocus: true,
                  style: TvButtonStyle.primary, onPressed: _feed.load),
              ]))
          else if (_feed.banner.isNotEmpty)
            TvReveal(child: TvHero(_feed.banner.first)),
          if (history.isNotEmpty)
            TvRow(title: s.continueWatching, height: 147, children: [
              for (final i in history) TvHistoryCard(i, key: ValueKey(i.contentId)),
            ]),
          if (myList.isNotEmpty)
            TvRow(title: s.myList, height: 212, children: [
              for (final m in myList) TvPosterCard(m, key: ValueKey((m.isSeries, m.slug))),
            ]),
          for (final row in _feed.content)
            TvRow(title: row.title, height: row.tiles.isEmpty ? 212 : 122, children: [
              for (final t in row.tiles)
                TvCard(
                  width: 196, height: 110,
                  onPressed: () => openTvListing(context, t.listing),
                  child: TileArt(t, fontSize: 15)),
              for (final (i, m) in row.items.indexed)
                if (row.ranked)
                  Ranked(i + 1, posterHeight: 200, key: ValueKey(m.id), child: TvPosterCard(m))
                else
                  TvPosterCard(m, key: ValueKey(m.id)),
              if (row.more case final more?) _seeAll(more),
            ]),
        ]);
    });
}
