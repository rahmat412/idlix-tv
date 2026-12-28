import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/models/catalog.dart';
import '../core/repository/my_list.dart';
import '../core/store/watch_history_store.dart';
import '../core/util/text.dart';
import '../downloads/download_item.dart';
import '../downloads/download_store.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../playback/player_engine.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/trailer.dart';
import '../ui/watched_mark.dart';
import 'detail_controller.dart';
import 'download_widgets.dart';
import 'listing_page.dart';
import 'media_widgets.dart';
import 'player_sheets.dart';
import 'player_view.dart';
import 'position_editor_layer.dart';

class DetailPage extends StatefulWidget {
  const DetailPage(this.args, {super.key, this.controller});
  final DetailArgs args;

  /// Injected by tests.
  final DetailController? controller;

  static Route<void> route(DetailArgs args) =>
      MaterialPageRoute(builder: (_) => DetailPage(args));

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late final _c = widget.controller ?? DetailController(widget.args);
  late final _engine = PlayerEngine(_c.session);
  final _playerKey = GlobalKey();
  bool _fullscreen = false;
  bool _editingPosition = false;
  bool _overviewOpen = false;

  @override
  void initState() {
    super.initState();
    _engine;
    _c.load();
  }

  @override
  void dispose() {
    if (_fullscreen) exitFullscreen();
    _engine.dispose();
    _c.session.dispose();
    _c.dispose();
    super.dispose();
  }

  void _setFullscreen(bool v) {
    if (v == _fullscreen) return;
    v ? enterFullscreen() : exitFullscreen();
    _engine.setFullscreen(v);
    setState(() => _fullscreen = v);
  }

  void _editPosition() {
    _setFullscreen(true);
    setState(() => _editingPosition = true);
  }

  void _back() {
    _fullscreen ? _setFullscreen(false) : Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_fullscreen,
    onPopInvokedWithResult: (popped, _) {
      // The position editor handles its own back press.
      if (!popped && !_editingPosition) _setFullscreen(false);
    },
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _engine.togglePlay,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _engine.seekBy(-10000),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _engine.seekBy(10000),
        const SingleActivator(LogicalKeyboardKey.keyF): () => _setFullscreen(!_fullscreen),
        if (_fullscreen && !_editingPosition)
          const SingleActivator(LogicalKeyboardKey.escape): () => _setFullscreen(false),
      },
      child: Focus(autofocus: true, child: _page()),
    ),
  );

  Widget _page() => Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([_c, _c.session]),
        builder: (context, _) {
          final player = _player();
          if (_fullscreen) {
            return Stack(fit: StackFit.expand, children: [
              player,
              if (_editingPosition)
                PositionEditorLayer(
                  onClose: () => setState(() => _editingPosition = false)),
            ]);
          }
          return Column(children: [
            ColoredBox(
              color: Colors.black,
              child: SafeArea(
                bottom: false,
                // Leaves room for the details on a wide window.
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
                  child: Center(
                    heightFactor: 1,
                    child: AspectRatio(aspectRatio: 16 / 9, child: player)))),
            ),
            Expanded(child: _body()),
          ]);
        },
      ),
  );

  Widget _player() {
    final e = _c.selected;
    final prev = _c.previousEpisode;
    return MobilePlayerView(
      key: _playerKey,
      engine: _engine,
      fullscreen: _fullscreen,
      onToggleFullscreen: () => _setFullscreen(!_fullscreen),
      onBack: _back,
      onPlayIdle: _c.playCurrent,
      onEditPosition: _editPosition,
      previewImage: e?.stillUrl.orNull ??
          _c.series?.backdropUrl.orNull ??
          _c.movie?.backdropUrl.orNull ??
          _c.series?.posterUrl ??
          _c.movie?.posterUrl,
      title: _c.title.orNull ?? _c.session.target?.historyTitle ?? _c.session.target?.title ?? '',
      subtitle: _c.session.target?.episodeTitle,
      onPrevious: prev == null ? null : () => _c.playEpisode(prev),
      upNext: [
        for (final u in _c.upcoming)
          UpNextEntry(
            'S${_c.season}E${u.episodeNumber} — ${u.name}', () => _c.playEpisode(u)),
      ],
    );
  }

  Widget _body() {
    if (_c.loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.red));
    }
    if (_c.error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
          Text(_c.error!, style: const TextStyle(color: AppColors.textMuted)),
          FilledButton(onPressed: _c.load, child: Text(S.current.retry)),
        ]),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge(
        [DownloadStore.instance, MyList.instance, WatchHistoryStore.instance]),
      builder: (context, _) => CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverList.list(children: [
            Text(_c.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            if (_c.tagline case final tagline?)
              Text(tagline, style: const TextStyle(
                fontSize: 13, fontStyle: FontStyle.italic, color: AppColors.textMuted)),
            const SizedBox(height: 8),
            _meta(),
            const SizedBox(height: 14),
            _playButton(),
            const SizedBox(height: 8),
            _actions(),
            ..._about(),
          ]),
        ),
        if (_c.isSeries) ..._episodes(),
        ..._cast(),
        if (_c.related.isNotEmpty)
          SliverToBoxAdapter(
            child: PosterRow(S.current.moreLikeThis, _c.related, onLeave: _engine.pause)),
        SliverToBoxAdapter(
          child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
      ]),
    );
  }

  Widget _meta() {
    final m = _c.movie, d = _c.series;
    final date = m?.releaseDate ?? d?.firstAirDate;
    final year = date?.split('-').first;
    final vote = formatRating(m?.voteAverage ?? d?.voteAverage);
    Widget chip(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(4)),
      child: child);
    const style = TextStyle(fontSize: 12, color: AppColors.textMuted);
    return Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (year.isNotBlank) Text(year!, style: style),
      if (vote != 'N/A' && vote != '0.0')
        chip(Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
          const Icon(Icons.star, size: 13, color: AppColors.gold),
          Text(vote, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ])),
      if ((m?.runtime ?? 0) > 0) Text('${m!.runtime} min', style: style),
      if (d != null) Text(S.current.seasonCount(d.numberOfSeasons), style: style),
      chip(Text(m?.quality.orNull?.toUpperCase() ?? 'HD',
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
    ]);
  }

  Widget _playButton() {
    final s = S.current;
    final session = _c.session;
    final e = _c.selected;
    final playing = session.stream != null;
    final text = session.loading
        ? s.connectingToMedia
        : playing
        ? s.nowPlaying(_c.selectedLabel ?? _c.title)
        : e != null && _c.resumable == null
        ? '${_c.playLabel}: ${e.name}'
        : _c.playLabel;
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton.icon(
        onPressed: session.loading || playing ? null : _c.playCurrent,
        style: FilledButton.styleFrom(
          disabledBackgroundColor: AppColors.redDark.withValues(alpha: 0.5),
          disabledForegroundColor: Colors.white70),
        icon: Icon(playing ? Icons.equalizer : Icons.play_arrow),
        label: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _action(Widget icon, String label, VoidCallback? onTap) => Expanded(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(spacing: 4, children: [
          SizedBox.square(dimension: 24, child: Center(child: icon)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
        ]),
      ),
    ),
  );

  Widget _actions() {
    final s = S.current;
    final e = _c.selected;
    final id = _c.isSeries ? e?.id : _c.movie?.id;
    final item = id == null ? null : DownloadStore.instance.byId(id);
    final entry = _c.listEntry;
    final listed = entry != null && MyList.instance.contains(entry);
    void start() => _c.isSeries ? (e == null ? null : _c.downloadEpisode(e, _c.selectedSeason)) : _c.downloadMovie();
    return Row(children: [
      _action(
        DownloadStateIcon(item),
        switch (item?.status) {
          null => s.downloadAction,
          DownloadStatus.completed => s.downloadDownloaded,
          DownloadStatus.paused => s.downloadPausedLabel(item!.progressPercent),
          DownloadStatus.failed => s.downloadFailedRetry,
          _ => '${item!.progressPercent}%',
        },
        id == null ? null : () => item == null ? start() : _downloadSheet(item)),
      _action(
        Icon(listed ? Icons.check : Icons.add),
        listed ? s.inMyList : s.myList,
        entry == null ? null : () => toggleMyList(context, entry)),
      if (_c.trailerUrl case final url?)
        _action(const Icon(Icons.smart_display_outlined), s.trailer, () => _openTrailer(url)),
      _action(const Icon(Icons.share, size: 20), s.share, _share),
    ]);
  }

  Future<void> _openTrailer(String url) async {
    unawaited(_engine.pause());
    if (await openTrailer(context, title: _c.title, url: url) || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(S.current.trailerNotOpened)));
  }

  void _share() {
    final link = 'https://idlixku.com/${_c.isSeries ? 'series' : 'movie'}/${_c.slug}';
    final box = context.findRenderObject() as RenderBox?;
    SharePlus.instance.share(ShareParams(
      text: S.current.shareMovieText(_c.title, link),
      // iPads refuse to open the share sheet without an anchor.
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size));
  }

  void _downloadSheet(DownloadItem item) => showDownloadSheet(context, item.contentId,
    onPlay: () {
      final e = _c.episodes.where((e) => e.id == item.contentId).firstOrNull;
      e == null ? _c.playCurrent() : _c.playEpisode(e);
    });


  Widget _overview(String text) {
    const style = TextStyle(fontSize: 13, height: 1.45, color: AppColors.textMuted);
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        maxLines: 3,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: box.maxWidth);
      final long = painter.didExceedMaxLines;
      painter.dispose();
      if (!long) return Text(text, style: style);
      return GestureDetector(
        onTap: () => setState(() => _overviewOpen = !_overviewOpen),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          Text(text,
            maxLines: _overviewOpen ? null : 3,
            overflow: _overviewOpen ? null : TextOverflow.ellipsis,
            style: style),
          Text(_overviewOpen ? S.current.showLess : S.current.showMore,
            style: const TextStyle(
              fontSize: 12, color: AppColors.red, fontWeight: FontWeight.bold)),
        ]));
    });
  }

  /// Null when there is nothing to open, so that it does not look tappable.
  VoidCallback? _opens(Listing? listing) => listing == null
      ? null
      : () {
          _engine.pause();
          openListing(context, listing);
        };

  List<Widget> _about() {
    final genres = _c.genres;
    final overview = (_c.movie?.overview ?? _c.series?.overview).orNull;
    return [
      if (genres.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final g in genres)
            Material(
              color: Colors.transparent,
              shape: const StadiumBorder(side: BorderSide(color: AppColors.border)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _opens(_c.ofGenre(g)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(g.name,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted))))),
        ]),
      ],
      if (overview != null) ...[
        const SizedBox(height: 12),
        _overview(overview),
      ],
      if (_c.credit case (final role, final people)) ...[
        const SizedBox(height: 4),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('$role:', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          for (final p in people) _maker(p),
        ]),
      ],
    ];
  }

  Widget _maker(Person person) {
    final open = _opens(_c.ofPerson(person, maker: true));
    return InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Text(person.name,
          style: TextStyle(
            fontSize: 12, color: AppColors.text,
            decoration: open == null ? null : TextDecoration.underline,
            decorationColor: AppColors.textDim))));
  }

  List<Widget> _episodes() {
    final s = S.current;
    final seasons = _c.series!.seasons;
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 0),
        sliver: SliverToBoxAdapter(
          child: Row(children: [
            Expanded(
              child: Text(s.episodes,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            if (_c.episodes.isNotEmpty)
              TextButton.icon(
                onPressed: _c.downloadAll,
                icon: const Icon(Icons.download, size: 18),
                label: Text(s.downloadAll, style: const TextStyle(fontSize: 12))),
          ]),
        ),
      ),
      if (seasons.length > 1)
        SliverToBoxAdapter(
          child: SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: seasons.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChip(
                label: Text(seasons[i].label),
                labelStyle: const TextStyle(fontSize: 12, color: Colors.white),
                selected: seasons[i].seasonNumber == _c.season,
                showCheckmark: false,
                selectedColor: AppColors.red,
                backgroundColor: AppColors.surface,
                side: const BorderSide(color: AppColors.border),
                onSelected: (_) => _c.selectSeason(seasons[i].seasonNumber)),
            ),
          ),
        ),
      if (_c.loadingEpisodes)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: AppColors.red)))),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        sliver: SliverList.separated(
          itemCount: _c.episodes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _episodeCard(_c.episodes[i])),
      ),
    ];
  }

  Widget _episodeCard(Episode e) {
    final selected = e.id == _c.selected?.id;
    final item = DownloadStore.instance.byId(e.id);
    return Material(
      color: selected ? AppColors.red.withValues(alpha: 0.12) : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? AppColors.red : Colors.transparent)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _c.playEpisode(e),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(spacing: 10, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 112, height: 63,
                child: Stack(fit: StackFit.expand, children: [
                  NetImage(e.stillUrl.orNull ?? _c.series!.backdropUrl),
                  const Center(child: Icon(Icons.play_circle_outline, color: Colors.white70)),
                  WatchedMark(WatchHistoryStore.instance.progressOf(e.id)),
                ]),
              ),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Text('${e.episodeNumber}. ${e.name}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold,
                    color: selected ? AppColors.red : AppColors.text)),
                if (e.overview.isNotBlank)
                  Text(e.overview!, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textDim)),
                Text([
                  if ((e.runtime ?? 0) > 0) '${e.runtime} min',
                  if (item != null)
                    item.status == DownloadStatus.completed
                        ? item.formattedSize
                        : '${item.progressPercent}%',
                ].join(' • '), style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ]),
            ),
            IconButton(
              tooltip: S.current.downloadAction,
              onPressed: () => item == null ? _c.downloadEpisode(e) : _downloadSheet(item),
              icon: SizedBox.square(dimension: 24, child: Center(child: DownloadStateIcon(item)))),
          ]),
        ),
      ),
    );
  }

  List<Widget> _cast() {
    final cast = _c.cast;
    if (cast.isEmpty) return const [];
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
        sliver: SliverToBoxAdapter(
          child: Text(S.current.cast,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 128,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: cast.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => SizedBox(
              width: 76,
              child: InkWell(
                onTap: _opens(_c.ofPerson(cast[i].person)),
                borderRadius: BorderRadius.circular(8),
                child: Column(spacing: 4, children: [
                ClipOval(
                  child: SizedBox.square(dimension: 64, child: NetImage(cast[i].profileUrl))),
                Text(cast[i].name, maxLines: 2, textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                if (cast[i].character.isNotBlank)
                  Text(cast[i].character!, maxLines: 1, textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: AppColors.textDim)),
              ])),
            ),
          ),
        ),
      ),
    ];
  }
}
