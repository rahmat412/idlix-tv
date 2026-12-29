import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/repository/my_list.dart';
import '../core/store/watch_history_store.dart';
import '../core/util/text.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../mobile/detail_controller.dart';
import '../mobile/media_widgets.dart' show Spinner;
import '../playback/playback_session.dart';
import '../ui/app_colors.dart';
import '../ui/comment_view.dart';
import '../ui/net_image.dart';
import '../ui/title_logo.dart';
import '../ui/title_standing.dart';
import '../ui/trailer.dart';
import '../ui/watched_mark.dart';
import 'tv_comments_page.dart';
import 'tv_listing_page.dart';
import 'tv_media.dart';
import 'tv_widgets.dart';

class TvDetailPage extends StatefulWidget {
  const TvDetailPage(this.args, {super.key, this.controller});
  final DetailArgs args;
  final DetailController? controller;

  @override
  State<TvDetailPage> createState() => _TvDetailPageState();
}

class _TvDetailPageState extends State<TvDetailPage> {
  late final _c = widget.controller ?? DetailController(widget.args);

  @override
  void initState() {
    super.initState();
    _c.load();
  }

  @override
  void dispose() {
    _c.session.dispose();
    _c.dispose();
    super.dispose();
  }

  Future<void> _play([Episode? e]) async {
    final m = _c.movie, d = _c.series;
    if (m != null) {
      await openTvPlayer(context, PlaybackTarget(
        contentId: m.id, contentType: 'movie', title: m.title, slug: m.slug,
        posterUrl: m.posterUrl, backdropUrl: m.backdropUrl));
    } else if (d != null) {
      final episode = e ?? _c.selected;
      if (episode == null) return;
      await openTvPlayer(context, PlaybackTarget.episode(
        seriesTitle: d.title, seriesSlug: d.slug, episode: episode,
        season: e == null ? _c.selectedSeason : _c.season,
        posterUrl: d.posterUrl, backdropUrl: d.backdropUrl));
    }
    if (mounted) await _c.followHistory();
  }

  Future<void> _openTrailer(String url) async {
    if (await openTrailer(context, title: _c.title, url: url) || !mounted) return;
    final s = S.current;
    await showTvDialog<void>(context,
      title: s.trailer, message: s.trailerNotOpened, actions: [(s.back, null)]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TvLineTraversal(child: ListenableBuilder(
      listenable: Listenable.merge([_c, _c.comments, WatchHistoryStore.instance]),
      builder: (context, _) {
        final s = S.current;
        if (_c.loading) return const TvLoading();
        if (_c.error != null) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
              Text(_c.error!),
              TvButton(label: s.retry, autofocus: true, onPressed: _c.load),
            ]));
        }
        final cast = _c.cast;
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          scrollCacheExtent: const ScrollCacheExtent.pixels(900),
          children: [
            TvReveal(child: _header(s)),
            if (_c.isSeries) ..._episodes(s),
            if (cast.isNotEmpty)
              TvRow(title: s.cast, height: 172, children: [
                for (final p in cast.take(12)) _castCard(p),
              ]),
            if (_c.related.isNotEmpty)
              TvRow(title: s.moreLikeThis, height: 212, children: [
                for (final m in _c.related) TvPosterCard(m, key: ValueKey(m.id)),
              ]),
            ..._comments(s),
          ]);
      })));

  Widget _header(S s) {
    final m = _c.movie, d = _c.series;
    final overview = m?.overview ?? d?.overview;
    final canPlay = !_c.isSeries || _c.selected != null;
    final entry = _c.listEntry;
    const muted = TextStyle(fontSize: 12, color: AppColors.textMuted);
    return SizedBox(
      height: 430,
      child: Stack(fit: StackFit.expand, children: [
        NetImage((m?.backdropUrl ?? d?.backdropUrl).orNull ?? m?.posterUrl ?? d?.posterUrl,
          alignment: Alignment.topCenter),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0x33141414), Color(0xB3141414), AppColors.tvBackground]))),
        Positioned(
          left: 28, right: 28, bottom: 12,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
            TitleLogo(_c.title, _c.logoUrl, width: 320, height: 84, fontSize: 32),
            if (_c.tagline case final tagline?)
              Text(tagline, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: muted.copyWith(fontStyle: FontStyle.italic)),
            Row(spacing: 12, children: [
              if (_c.rating case final rating?) ...[
                const Icon(Icons.star, size: 15, color: AppColors.gold),
                Text('$rating / 10', style: const TextStyle(fontSize: 12)),
              ],
              for (final fact in [..._c.facts, ?_c.quality]) Text(fact, style: muted),
              if (_c.status case final status?)
                Text(status, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ]),
            if (TitleStanding.hasAny(_c)) TitleStanding(_c),
            if (_c.genres.isNotEmpty)
              Row(spacing: 8, children: [
                for (final g in _c.genres.take(5)) _link(g.name, _c.ofGenre(g)),
              ]),
            if (overview.isNotBlank)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Text(overview!, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13, height: 1.4, color: AppColors.textMuted))),
            if (_c.credit case (final role, final people))
              Row(spacing: 8, children: [
                Text('$role:', style: muted),
                for (final p in people.take(4)) _link(p.name, _c.ofPerson(p, maker: true)),
              ]),
            Row(spacing: 12, children: [
              if (canPlay)
                TvButton(
                  label: _c.playLabel,
                  icon: Icons.play_arrow, style: TvButtonStyle.primary,
                  autofocus: true, onPressed: _play),
              if (entry != null) ...[
                TvSaveButton(MyList.instance, entry, autofocus: !canPlay),
                TvSaveButton(Favourites.instance, entry),
              ],
              if (_c.trailerUrl case final url?)
                TvButton(
                  label: s.trailer, icon: Icons.smart_display_outlined,
                  onPressed: () => _openTrailer(url)),
            ]),
          ])),
      ]));
  }

  List<Widget> _comments(S s) {
    final feed = _c.comments;
    if (feed.failed && feed.comments.isEmpty) {
      return [
        TvRow(title: s.commentsNotLoaded, height: 60, children: [
          TvButton(label: s.retry, icon: Icons.refresh, onPressed: feed.refresh),
        ]),
      ];
    }
    if (feed.comments.isEmpty) return const [];
    return [
      TvRow(title: commentsTitle(feed), height: 150, children: [
        for (final c in feed.comments.take(8))
          TvCard(
            key: ValueKey(c.id),
            width: 300, height: 140, grows: true,
            onPressed: () => _openComments(c.id),
            child: Padding(
              padding: const EdgeInsets.all(12), child: CommentView(c, lines: 3))),
        TvButton(
          label: s.allComments, icon: Icons.arrow_forward,
          onPressed: () => _openComments(feed.comments.first.id)),
      ]),
    ];
  }

  void _openComments(String startAt) => Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(builder: (_) => TvCommentsPage(
      _c.comments, targets: _c.commentTargets, startAt: startAt)));

  List<Widget> _episodes(S s) => [
    TvRow(title: s.selectSeasonEpisode, height: 52, children: [
      for (final season in _c.series!.seasons)
        TvButton(
          key: ValueKey(season.seasonNumber),
          label: season.label,
          selected: season.seasonNumber == _c.season,
          onPressed: () => _c.selectSeason(season.seasonNumber)),
      if (_c.episodes.length > 1)
        TvButton(
          label: _c.newestFirst ? s.oldestFirst : s.newestFirst,
          icon: Icons.swap_vert, style: TvButtonStyle.ghost, onPressed: _c.toggleOrder),
    ]),
    const SizedBox(height: 10),
    SizedBox(
      height: 188,
      child: _c.loadingEpisodes
          ? const Spinner()
          : FocusTraversalGroup(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: _c.listedEpisodes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (_, i) => Center(child: _episodeCard(_c.listedEpisodes[i]))))),
  ];

  Widget _episodeCard(Episode e) => TvCard(
    width: 200, height: 176, grows: true,
    onPressed: () => _play(e),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 108,
        child: Stack(fit: StackFit.expand, children: [
          NetImage(e.stillUrl.orNull ?? _c.series!.backdropUrl),
          WatchedMark(WatchHistoryStore.instance.progressOf(e.id)),
          Positioned(
            top: 6, left: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.red, borderRadius: BorderRadius.circular(4)),
              child: Text(S.current.episodeBadge(e.episodeNumber),
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)))),
        ])),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
            Text('${e.episodeNumber}. ${e.name}', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
            Flexible(
              child: Text(e.overview ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9, color: AppColors.textMuted))),
            Text(e.facts.join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9, color: AppColors.textMuted)),
          ]))),
    ]));

  Widget _link(String label, Listing? listing) => Flexible(
    child: listing == null
        ? Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted))
        : TvButton(label: label, compact: true, onPressed: () => openTvListing(context, listing)));

  /// Focusable even without titles, so that the row can be scrolled through.
  Widget _castCard(CastMember p) => TvFocusable(
    onPressed: switch (_c.ofPerson(p.person)) {
      null => null,
      final listing => () => openTvListing(context, listing),
    },
    builder: (_, focused) => TvGrow(focused, child: Container(
      width: 100, height: 160,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: focused ? AppColors.tvCard : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: focused ? Colors.white : Colors.transparent, width: 2)),
      child: Column(spacing: 4, children: [
        ClipOval(child: SizedBox.square(dimension: 70, child: NetImage(p.profileUrl))),
        Text(p.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11)),
        if (p.character.isNotBlank)
          Text(p.character!, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9, color: AppColors.textMuted)),
      ]))));
}
