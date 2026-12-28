import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/repository/my_list.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import '../mobile/detail_controller.dart';
import '../mobile/media_widgets.dart' show Spinner;
import '../playback/playback_session.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import 'tv_media.dart';
import 'tv_widgets.dart';

class TvDetailPage extends StatefulWidget {
  const TvDetailPage({super.key, required this.series, required this.slug, this.controller});
  final bool series;
  final String slug;
  final DetailController? controller;

  @override
  State<TvDetailPage> createState() => _TvDetailPageState();
}

class _TvDetailPageState extends State<TvDetailPage> {
  late final _c = widget.controller ??
      DetailController(DetailArgs(
        contentType: widget.series ? 'series' : 'movie', slug: widget.slug));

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

  void _play([Episode? e]) {
    final m = _c.movie, d = _c.series;
    if (m != null) {
      openTvPlayer(context, PlaybackTarget(
        contentId: m.id, contentType: 'movie', title: m.title, slug: m.slug,
        posterUrl: m.posterUrl, backdropUrl: m.backdropUrl));
    } else if (d != null) {
      final episode = e ?? _c.episodes.firstOrNull;
      if (episode == null) return;
      openTvPlayer(context, PlaybackTarget.episode(
        seriesTitle: d.title, seriesSlug: d.slug, season: _c.season, episode: episode,
        posterUrl: d.posterUrl, backdropUrl: d.backdropUrl));
    }
  }

  Future<void> _toggleMyList(MediaItem entry) async {
    final failure = await MyList.instance.toggle(entry);
    if (failure == null || !mounted) return;
    final s = S.current;
    await showTvDialog<void>(context,
      title: s.myListNotChangedTitle, message: s.myListNotChanged(failure.limit),
      actions: [(s.back, null)]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TvLineTraversal(child: ListenableBuilder(
      listenable: Listenable.merge([_c, MyList.instance]),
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
        final cast = _c.movie?.cast ?? _c.series?.cast ?? const <CastMember>[];
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          scrollCacheExtent: const ScrollCacheExtent.pixels(900),
          children: [
            TvReveal(child: _header(s)),
            if (_c.isSeries) ..._episodes(s),
            if (cast.isNotEmpty)
              TvRow(title: s.cast, height: 168, children: [
                for (final p in cast.take(12)) _castCard(p),
              ]),
          ]);
      })));

  Widget _header(S s) {
    final m = _c.movie, d = _c.series;
    final vote = formatRating(m?.voteAverage ?? d?.voteAverage);
    final date = m?.releaseDate ?? d?.firstAirDate;
    final genres = (m?.genres ?? d?.genres ?? const <Genre>[]).map((g) => g.name).join(', ');
    final overview = m?.overview ?? d?.overview;
    final canPlay = !_c.isSeries || _c.episodes.isNotEmpty;
    final entry = _c.listEntry;
    final listed = entry != null && MyList.instance.contains(entry);
    const muted = TextStyle(fontSize: 12, color: AppColors.textMuted);
    return SizedBox(
      height: 380,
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
            Text(_c.title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
            Row(spacing: 12, children: [
              if (vote != 'N/A') ...[
                const Icon(Icons.star, size: 15, color: AppColors.gold),
                Text('$vote / 10', style: const TextStyle(fontSize: 12)),
              ],
              if (date.isNotBlank) Text(date!.split('-').first, style: muted),
              if (genres.isNotEmpty) Flexible(child: Text(genres, maxLines: 1, style: muted)),
            ]),
            if (overview.isNotBlank)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Text(overview!, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13, height: 1.4, color: AppColors.textMuted))),
            Row(spacing: 12, children: [
              if (canPlay)
                TvButton(
                  label: _c.isSeries ? s.playEpisode1 : s.playNow,
                  icon: Icons.play_arrow, style: TvButtonStyle.primary,
                  autofocus: true, onPressed: _play),
              if (entry != null)
                TvButton(
                  label: listed ? s.inMyList : s.myList,
                  icon: listed ? Icons.check : Icons.add,
                  autofocus: !canPlay, onPressed: () => _toggleMyList(entry)),
            ]),
          ])),
      ]));
  }

  List<Widget> _episodes(S s) => [
    TvRow(title: s.selectSeasonEpisode, height: 52, children: [
      for (final season in _c.series!.seasons)
        TvButton(
          key: ValueKey(season.seasonNumber),
          label: season.label,
          selected: season.seasonNumber == _c.season,
          onPressed: () => _c.selectSeason(season.seasonNumber)),
    ]),
    const SizedBox(height: 10),
    SizedBox(
      height: 176,
      child: _c.loadingEpisodes
          ? const Spinner()
          : FocusTraversalGroup(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                itemCount: _c.episodes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (_, i) => _episodeCard(_c.episodes[i])))),
  ];

  Widget _episodeCard(Episode e) => TvCard(
    width: 200, height: 176,
    onPressed: () => _play(e),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 108,
        child: Stack(fit: StackFit.expand, children: [
          NetImage(e.stillUrl.orNull ?? _c.series!.backdropUrl),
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
              child: Text(e.overview ?? '', maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9, color: AppColors.textMuted))),
          ]))),
    ]));

  /// Focusable only so that the row can be scrolled through.
  Widget _castCard(CastMember p) => TvFocusable(
    builder: (_, focused) => Container(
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
      ])));
}
