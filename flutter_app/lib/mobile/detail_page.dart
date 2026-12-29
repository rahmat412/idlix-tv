import 'dart:async';
import 'dart:math' as math;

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
import '../ui/more_text.dart';
import '../ui/saved_titles_look.dart';
import '../ui/title_logo.dart';
import '../ui/title_standing.dart';
import '../ui/trailer.dart';
import '../ui/watched_mark.dart';
import 'card_row.dart';
import 'comments_sheet.dart';
import 'detail_controller.dart';
import 'download_widgets.dart';
import 'listing_page.dart';
import 'media_widgets.dart';
import 'player_sheets.dart';
import 'player_view.dart';
import 'position_editor_layer.dart';
import 'watch_parties_page.dart';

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
  final _playerKey = GlobalKey<MobilePlayerViewState>();
  bool _fullscreen = false;
  bool _editingPosition = false;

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

  /// Computers and tablets on their side: a video takes the whole window, as
  /// 16:9 beside the details would leave either of them too small.
  bool get _takesWindow {
    final window = MediaQuery.sizeOf(context);
    return isWide(context) && window.width > window.height &&
        (usesMouse || window.shortestSide >= 600) && !_c.session.isIdle;
  }

  /// Whether leaving the video shows the details, instead of the page before.
  bool get _hasDetails => _takesWindow && !widget.args.autoPlay;

  /// Room for a large picture with the title on it, that scrolls with the page.
  bool get _roomy => isWide(context) && MediaQuery.sizeOf(context).height >= 500;

  double get _margin => _roomy ? homeMargin(context) : 16;

  void _back() {
    if (_fullscreen && !_takesWindow) return _setFullscreen(false);
    final stay = _hasDetails;
    _setFullscreen(false);
    stay ? _c.session.stop() : Navigator.pop(context);
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts() {
    final player = _playerKey.currentState;
    if (player == null || _c.session.isIdle || _editingPosition) return const {};
    return {
      const SingleActivator(LogicalKeyboardKey.space): player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.keyK): player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => player.seek(-10),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => player.seek(10),
      if (usesMouse && (_fullscreen || _takesWindow)) ...{
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => player.changeVolume(0.1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => player.changeVolume(-0.1),
      },
      const SingleActivator(LogicalKeyboardKey.keyM): player.toggleMute,
      const SingleActivator(LogicalKeyboardKey.keyF): () => _setFullscreen(!_fullscreen),
      if (_fullscreen)
        const SingleActivator(LogicalKeyboardKey.escape): () => _setFullscreen(false),
    };
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_c, _c.session]),
    builder: (context, _) => PopScope(
      canPop: !_fullscreen && !_hasDetails,
      onPopInvokedWithResult: (popped, _) {
        // The position editor handles its own back press.
        if (!popped && !_editingPosition) _back();
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          for (final MapEntry(key: keys, value: act) in _shortcuts().entries) {
            if (!keys.accepts(event, HardwareKeyboard.instance)) continue;
            act();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(body: _page()))));

  Widget _page() {
    final player = _player();
    if (_fullscreen || _takesWindow) {
      return Stack(fit: StackFit.expand, children: [
        player,
        if (_editingPosition)
          PositionEditorLayer(onClose: () => setState(() => _editingPosition = false)),
      ]);
    }
    if (_roomy && _c.session.isIdle) {
      return Stack(fit: StackFit.expand, children: [
        _body(picture: true),
        Align(
          alignment: Alignment.topLeft,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: IconButton(
                tooltip: S.current.back, iconSize: 32, onPressed: _back,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black45, foregroundColor: Colors.white),
                icon: const Icon(Icons.arrow_back))))),
      ]);
    }
    final window = MediaQuery.sizeOf(context);
    return Column(children: [
      ColoredBox(
        color: Colors.black,
        child: SafeArea(
          top: !usesMouse,
          bottom: false,
          child: SizedBox(
            width: double.infinity,
            // Leaves room for the details on a wide window.
            height: math.min(window.width * 9 / 16, window.height * 0.6),
            child: player))),
      Expanded(child: _body()),
    ]);
  }

  Widget _player() {
    final e = _c.selected;
    final prev = _c.previousEpisode;
    return MobilePlayerView(
      key: _playerKey,
      engine: _engine,
      fullscreen: _fullscreen,
      fillsWindow: _fullscreen || _takesWindow,
      onToggleFullscreen: () => _setFullscreen(!_fullscreen),
      onBack: _back,
      onPlayIdle: _c.playCurrent,
      onEditPosition: _editPosition,
      previewImage: e?.stillUrl.orNull ?? _picture,
      title: _c.title.orNull ?? _c.session.target?.historyTitle ?? _c.session.target?.title ?? '',
      logoUrl: _c.logoUrl,
      subtitle: _c.session.target?.episodeTitle,
      onPrevious: prev == null ? null : () => _c.playEpisode(prev),
    );
  }

  String? get _picture => _c.series?.backdropUrl.orNull ??
      _c.movie?.backdropUrl.orNull ??
      _c.series?.posterUrl ??
      _c.movie?.posterUrl;

  Widget _body({bool picture = false}) {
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
        [DownloadStore.instance, MyList.instance, Favourites.instance, WatchHistoryStore.instance]),
      builder: (context, _) => CustomScrollView(slivers: [
        if (picture) ...[
          SliverToBoxAdapter(child: _hero()),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(_margin, 12, _margin, 0),
            sliver: SliverToBoxAdapter(child: _aboutBeside())),
        ] else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(_margin, 12, _margin, 0),
            sliver: SliverList.list(children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TitleLogo(_c.title, _c.logoUrl,
                  width: 260, height: 72, fontSize: 20, snug: true)),
              const SizedBox(height: 4),
              ?_tagline(),
              const SizedBox(height: 6),
              _meta(),
              const SizedBox(height: 12),
              SizedBox(width: double.infinity, child: _playButton()),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (icon, label, onTap) in _actions(short: true)) _action(icon, label, onTap),
              ]),
              if (TitleStanding.hasAny(_c)) TitleStanding(_c),
              if (_c.genres.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 8), child: _genres()),
              if (_overview case final overview?)
                Padding(padding: const EdgeInsets.only(top: 10), child: overview),
              ?_credit(),
              Padding(padding: const EdgeInsets.only(top: 6), child: _comments()),
            ])),
        if (_c.isSeries) ..._episodes(),
        ..._cast(),
        if (_c.related.isNotEmpty)
          SliverToBoxAdapter(
            child: PosterRow(S.current.moreLikeThis, _c.related,
              onLeave: _engine.pause, margin: _margin)),
        SliverToBoxAdapter(
          child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
      ]),
    );
  }

  /// The title on its picture, with what can be done with it.
  Widget _hero() {
    final window = MediaQuery.sizeOf(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: math.min(window.width * 9 / 16, window.height * 0.68)),
      child: Stack(alignment: Alignment.bottomLeft, children: [
        // Short of the shade, or its last line would show through.
        Positioned.fill(
          bottom: 1, child: NetImage(_picture, alignment: Alignment.topCenter)),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                stops: [0, 0.65], colors: [Color(0xD90E0E12), Colors.transparent])))),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                stops: [0, 0.2, 0.5, 1],
                colors: [
                  Color(0x800E0E12), Colors.transparent, Colors.transparent,
                  AppColors.background,
                ])))),
        Padding(
          padding: EdgeInsets.fromLTRB(_margin, 72, _margin, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              TitleLogo(_c.title, _c.logoUrl,
                width: 360, height: 130, fontSize: 34, snug: true),
              ?_tagline(),
              Wrap(
                spacing: 20, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center,
                children: [_meta(), if (TitleStanding.hasAny(_c)) TitleStanding(_c)]),
              Wrap(spacing: 10, runSpacing: 8, children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420), child: _playButton()),
                for (final (icon, label, onTap) in _actions())
                  SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(backgroundColor: Colors.black38),
                      onPressed: onTap, icon: icon, label: Text(label))),
              ]),
            ])),
      ]));
  }

  Widget _aboutBeside() {
    final about = [?_overview, if (_c.genres.isNotEmpty) _genres(), ?_credit()];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 40, children: [
      if (about.isNotEmpty)
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: about)),
      Expanded(flex: 2, child: _comments()),
    ]);
  }

  Widget _comments() => CommentsCard(_c.comments, onOpen: () {
    final window = MediaQuery.sizeOf(context);
    final video = MediaQuery.paddingOf(context).top + window.width * 9 / 16;
    showComments(context, _c.comments,
      targets: () => _c.commentTargets,
      // Below the video of a phone, which goes on meanwhile.
      height: _roomy ? 0.85 : (1 - video / window.height).clamp(0.5, 0.9),
      barrier: _roomy ? null : Colors.transparent);
  });

  Widget? _tagline() => switch (_c.tagline) {
    null => null,
    final tagline => Text(tagline, style: const TextStyle(
      fontSize: 13, fontStyle: FontStyle.italic, color: AppColors.textMuted)),
  };

  Widget _meta() {
    Widget chip(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(4)),
      child: child);
    const small = TextStyle(fontSize: 11, fontWeight: FontWeight.bold);
    return Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (_c.rating case final rating?)
        chip(Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
          const Icon(Icons.star, size: 13, color: AppColors.gold),
          Text(rating, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ])),
      for (final fact in _c.facts)
        Text(fact, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      for (final label in [?_c.quality, ?_c.status]) chip(Text(label, style: small)),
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
      height: 44,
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
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(spacing: 2, children: [
          SizedBox.square(dimension: 24, child: Center(child: icon)),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, height: 1.2, color: AppColors.textMuted)),
        ]),
      ),
    ),
  );

  List<(Widget, String, VoidCallback?)> _actions({bool short = false}) {
    final s = S.current;
    final e = _c.selected;
    final id = _c.isSeries ? e?.id : _c.movie?.id;
    final item = id == null ? null : DownloadStore.instance.byId(id);
    void start() => _c.isSeries ? (e == null ? null : _c.downloadEpisode(e, _c.selectedSeason)) : _c.downloadMovie();
    return [
      (
        DownloadStateIcon(item),
        switch (item?.status) {
          null => s.downloadAction,
          DownloadStatus.completed => s.downloadDownloaded,
          DownloadStatus.paused => s.downloadPausedLabel(item!.progressPercent),
          DownloadStatus.failed => s.downloadFailedRetry,
          _ => '${item!.progressPercent}%',
        },
        id == null ? null : () => item == null ? start() : _downloadSheet(item),
      ),
      for (final list in [MyList.instance, Favourites.instance])
        _saveAction(list, _c.listEntry, short: short),
      if (_c.trailerUrl case final url?)
        (const Icon(Icons.smart_display_outlined), s.trailer, () => _openTrailer(url)),
      (
        const Icon(Icons.groups),
        s.watchParty,
        id == null ? null : () => _watchTogether(id),
      ),
      (const Icon(Icons.share, size: 20), s.share, _share),
    ];
  }

  (Widget, String, VoidCallback?) _saveAction(
      SavedTitles list, MediaItem? title, {required bool short}) {
    final saved = title != null && list.contains(title);
    final label = list.label(saved: saved);
    final shown = short ? list.shortLabel(saved: saved) : label;
    return (
      Icon(list.icon(saved: saved), semanticLabel: shown == label ? null : label),
      shown,
      title == null ? null : () => toggleSaved(context, list, title),
    );
  }

  Future<void> _watchTogether(String id) async {
    unawaited(_engine.pause());
    await openWatchParty(
      context, contentType: _c.isSeries ? 'episode' : 'movie', contentId: id);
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

  /// Null when there is nothing to open, so that it does not look tappable.
  VoidCallback? _opens(Listing? listing) => listing == null
      ? null
      : () {
          _engine.pause();
          openListing(context, listing);
        };

  Widget _genres() => Wrap(spacing: 6, runSpacing: 6, children: [
    for (final g in _c.genres)
      Material(
        color: Colors.transparent,
        shape: const StadiumBorder(side: BorderSide(color: AppColors.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _opens(_c.ofGenre(g)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(g.name,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted))))),
  ]);

  Widget? get _overview => switch ((_c.movie?.overview ?? _c.series?.overview).orNull) {
    null => null,
    final text => MoreText(text, lines: _roomy ? 5 : 3, style: const TextStyle(
      fontSize: 13, height: 1.45, color: AppColors.textMuted)),
  };

  Widget? _credit() => switch (_c.credit) {
    null => null,
    (final role, final people) => Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('$role:', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      for (final p in people) _maker(p),
    ]),
  };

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
        padding: EdgeInsets.fromLTRB(_margin, 12, _margin - 8, 0),
        sliver: SliverToBoxAdapter(
          child: Row(children: [
            Expanded(
              child: Text(s.episodes,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            if (_c.episodes.length > 1)
              IconButton(
                tooltip: _c.newestFirst ? s.oldestFirst : s.newestFirst,
                onPressed: _c.toggleOrder,
                icon: const Icon(Icons.swap_vert, size: 20)),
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
              padding: EdgeInsets.symmetric(horizontal: _margin),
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
        padding: EdgeInsets.fromLTRB(_margin, 4, _margin, 0),
        sliver: _roomy
            ? SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 520, mainAxisSpacing: 8, crossAxisSpacing: 8,
                  mainAxisExtent:
                      20 + math.max(63, MediaQuery.textScalerOf(context).scale(46) * 1.45 + 4)),
                itemCount: _c.listedEpisodes.length,
                itemBuilder: (_, i) => _episodeCard(_c.listedEpisodes[i]))
            : SliverList.separated(
                itemCount: _c.listedEpisodes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) => _episodeCard(_c.listedEpisodes[i])),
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
                  ...e.facts,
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
        padding: EdgeInsets.fromLTRB(_margin, 16, _margin, 8),
        sliver: SliverToBoxAdapter(
          child: Text(S.current.cast,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 72 + MediaQuery.textScalerOf(context).scale(47),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: _margin),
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
