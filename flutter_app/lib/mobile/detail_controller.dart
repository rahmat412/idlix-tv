import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/models/watch_history_item.dart';
import '../core/repository/idlix_repository.dart';
import '../core/store/watch_history_store.dart';
import '../core/util/subdl_title_cleaner.dart';
import '../core/util/text.dart';
import '../downloads/download_item.dart';
import '../downloads/download_manager.dart';
import '../downloads/download_store.dart';
import '../features/comments_feed.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../playback/playback_session.dart';

/// Where a detail page was opened from and what it should resume.
class DetailArgs {
  const DetailArgs({
    required this.contentType,
    required this.slug,
    this.autoPlay = false,
    this.contentId,
    this.season,
    this.episode,
  });

  factory DetailArgs.media(MediaItem m, {bool autoPlay = false}) => DetailArgs(
    contentType: m.isSeries ? 'series' : 'movie', slug: m.slug, autoPlay: autoPlay,
    contentId: m.episode == null ? null : m.id, season: m.season, episode: m.episode);

  factory DetailArgs.history(WatchHistoryItem i) => DetailArgs(
    contentType: i.contentType, slug: i.slug.orNull ?? i.contentId, autoPlay: true,
    contentId: i.contentId, season: i.seasonNumber, episode: i.episodeNumber);

  factory DetailArgs.download(DownloadItem i) => DetailArgs(
    contentType: i.contentType, slug: i.slug.orNull ?? i.contentId, autoPlay: true,
    contentId: i.contentId, season: i.seasonNumber, episode: i.episodeNumber);

  final String contentType, slug;
  final bool autoPlay;
  final String? contentId;
  final int? season, episode;
}

/// Loads a title and drives [session]. Works offline from the watch history
/// and the downloads when the server cannot be reached.
class DetailController extends ChangeNotifier {
  DetailController(this.args, {PlaybackSession? session, IdlixRepository? repository})
    : session = session ?? PlaybackSession(),
      _repo = repository ?? IdlixRepository.instance {
    this.session.addListener(_followSession);
  }

  final DetailArgs args;
  final PlaybackSession session;
  final IdlixRepository _repo;

  bool loading = true;
  bool loadingEpisodes = false;
  String? error;
  MovieDetail? movie;
  SeriesDetail? series;
  int season = 1;
  List<Episode> episodes = const [];
  Episode? selected;

  /// The season of [selected]; [season] is the one being looked at.
  int selectedSeason = 1;
  List<MediaItem> related = const [];
  TitleCounts counts = const TitleCounts();

  /// Its place among today's most watched, when it is one of them.
  int? rank;
  bool newestFirst = false;
  late final comments = CommentsFeed(_repo);
  int _episodesRequest = 0;
  bool _disposed = false;

  bool get isSeries => series != null;
  String get slug => series?.slug ?? movie?.slug ?? args.slug;
  String get title => series?.title ?? movie?.title ?? '';

  String? get tagline => (series?.tagline ?? movie?.tagline).orNull;
  String? get trailerUrl => series?.trailerUrl ?? movie?.trailerUrl;

  List<Genre> get genres => movie?.genres ?? series?.genres ?? const [];
  List<CastMember> get cast => movie?.cast ?? series?.cast ?? const [];

  /// Who made it, with the role in front.
  (String, List<Person>)? get credit {
    final s = S.current;
    if (movie?.director case final person?) return (s.director, [person]);
    final creators = series?.creators ?? const [];
    return creators.isEmpty ? null : (s.createdBy, creators);
  }

  /// Everything of a genre, or null when the title does not say which it is.
  Listing? ofGenre(Genre genre) => genre.slug.isBlank
      ? null
      : Listing(genre.name, (page) => _repo.browse(page: page, genre: genre.slug));

  /// Everything of a person, or null when the title does not say who it is.
  Listing? ofPerson(Person person, {bool maker = false}) => switch (person.id) {
    null => null,
    final id => Listing(person.name, (_) => _repo.person(id, madeFirst: maker)),
  };

  String get logoUrl => series?.logoUrl ?? movie?.logoUrl ?? '';
  String? get country => (series?.country ?? movie?.country).orNull;
  String? get language => (series?.language ?? movie?.language).orNull;

  String? get quality => movie?.quality.orNull?.toUpperCase();
  String? get rating => switch (formatRating(series?.voteAverage ?? movie?.voteAverage)) {
    'N/A' || '0.0' => null,
    final rating => rating,
  };

  /// Year, length and origin, as far as they are known.
  List<String> get facts {
    final s = S.current, minutes = movie?.runtime ?? 0;
    final year = (series?.firstAirDate ?? movie?.releaseDate)?.split('-').first;
    return [
      ?year.orNull,
      if (minutes > 0) s.minutes(minutes),
      if (series case final d?) s.seasonCount(d.numberOfSeasons),
      if (country case final code?) s.country(code),
      ?language?.toUpperCase(),
    ];
  }

  /// Whether more episodes of a series are to come.
  String? get status => switch (series?.status) {
    'Returning Series' || 'In Production' => S.current.ongoing,
    'Ended' => S.current.ended,
    'Canceled' => S.current.canceled,
    _ => null,
  };

  /// [episodes] in the order the viewer wants to see them.
  List<Episode> get listedEpisodes => newestFirst ? episodes.reversed.toList() : episodes;

  void toggleOrder() {
    newestFirst = !newestFirst;
    notifyListeners();
  }

  /// The whole title first, then the episode that is chosen.
  List<CommentTarget> get commentTargets {
    final m = movie, d = series, e = selected;
    return [
      if (m != null) (type: 'movie', id: m.id, label: m.title),
      if (d != null) (type: 'tv_series', id: d.id, label: S.current.wholeSeries),
      if (d != null && e != null) (type: 'episode', id: e.id, label: selectedLabel!),
    ];
  }

  /// "S1E9", or null for a film.
  String? get selectedLabel =>
      selected == null ? null : 'S${selectedSeason}E${selected!.episodeNumber}';

  /// Where [playCurrent] continues, or null when it starts from the beginning.
  WatchHistoryItem? get resumable {
    final item = WatchHistoryStore.instance.find(selected?.id ?? movie?.id ?? '');
    return item != null && item.isUnfinished ? item : null;
  }

  String get playLabel {
    final s = S.current, label = selectedLabel, left = resumable?.minutesLeft;
    if (left == null) return label == null ? s.playNow : '${s.play} $label';
    return '${[s.resume, ?label].join(' ')} • ${s.remainingMinutes(left)}';
  }

  /// The title as it is kept in My List and Favourites.
  MediaItem? get listEntry {
    final m = movie, d = series;
    if (d != null) {
      return MediaItem(
        id: d.id, title: d.title, slug: d.slug, contentType: 'tv_series',
        posterPath: d.posterPath, releaseDate: d.firstAirDate, voteAverage: d.voteAverage);
    }
    if (m == null) return null;
    return MediaItem(
      id: m.id, title: m.title, slug: m.slug, posterPath: m.posterPath,
      releaseDate: m.releaseDate, voteAverage: m.voteAverage, quality: m.quality);
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    if (!loading) comments.follow(commentTargets);
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_followSession);
    comments.dispose();
    super.dispose();
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();

    final history = WatchHistoryStore.instance.value.firstWhereOrNull((i) =>
        i.contentId == args.contentId ||
        i.contentId == args.slug ||
        (args.contentId == null && i.slug.isNotBlank && i.slug == args.slug));
    final downloads = DownloadStore.instance;
    final download = downloads.byId(args.contentId ?? args.slug) ??
        downloads.bySlug(args.slug).firstOrNull;
    final slug = history?.slug.orNull ?? download?.slug.orNull ?? args.slug;
    // An episode that was asked for goes before the one that was left off.
    final left = args.season == null ? history : null;
    final targetId = args.contentId ?? left?.contentId;
    final targetSeason = args.season ?? left?.seasonNumber;
    final targetEpisode = args.episode ?? left?.episodeNumber;
    final asSeries = isSeriesType(args.contentType) ||
        isSeriesType(history?.contentType) ||
        isSeriesType(download?.contentType) ||
        targetSeason != null;

    // Resuming never has to wait for the detail page.
    var started = false;
    if (args.autoPlay) {
      final quick = _quickTarget(slug, history, download);
      if (quick != null) {
        started = true;
        unawaited(session.play(quick));
      }
    }

    if (asSeries) {
      await _loadSeries(slug, history, targetId, targetSeason, targetEpisode);
    } else {
      await _loadMovie(slug, history, download);
    }
    if (_disposed) return;
    loading = false;
    notifyListeners();
    if (args.autoPlay && !started && error == null) playCurrent();
    if (error != null) return;
    if (!args.autoPlay) if (_currentTarget case final t?) PlaybackSession.prepare(t);
    unawaited(_loadRelated());
    unawaited(_loadStanding());
  }

  Future<void> _loadStanding() async {
    final id = series?.id ?? movie!.id;
    Future<void> add(Future<void> Function() load) async {
      try {
        await load();
        notifyListeners();
      } catch (e) {
        debugPrint('Numbers not loaded: ${e.runtimeType}');
      }
    }
    await Future.wait([
      add(() async => counts = await _repo.counts(id, series: isSeries)),
      add(() async => rank = (await _repo.ranks(series: isSeries))[id]),
    ]);
  }

  Future<void> _loadRelated() async {
    try {
      final items = await _repo.related(slug, series: isSeries);
      related = [for (final i in items) if (i.slug.isNotBlank) i];
      notifyListeners();
    } catch (e) {
      debugPrint('Similar titles not loaded: ${e.runtimeType}');
    }
  }

  PlaybackTarget? _quickTarget(String slug, WatchHistoryItem? h, DownloadItem? d) {
    if (h != null && h.contentType == 'movie') {
      return PlaybackTarget(
        contentId: h.contentId, contentType: 'movie', title: h.title, slug: slug,
        posterUrl: h.posterUrl, backdropUrl: h.backdropUrl);
    }
    if (h != null && h.contentType == 'episode') {
      final name = h.episodeTitle.orNull;
      return PlaybackTarget(
        contentId: h.contentId, contentType: 'episode',
        title: name == null ? h.title : '${h.title} - $name',
        historyTitle: h.title, episodeTitle: name, slug: slug,
        posterUrl: h.posterUrl, backdropUrl: h.backdropUrl,
        season: h.seasonNumber, episode: h.episodeNumber);
    }
    if (d != null && d.contentId == args.contentId) {
      return PlaybackTarget(
        contentId: d.contentId, contentType: d.contentType, title: d.title,
        historyTitle: d.seriesTitle ?? d.title, episodeTitle: d.episodeTitle, slug: slug,
        posterUrl: d.posterUrl, backdropUrl: d.backdropUrl,
        season: d.seasonNumber, episode: d.episodeNumber);
    }
    return null;
  }

  // Series -----------------------------------------------------------------

  Future<void> _loadSeries(
    String slug, WatchHistoryItem? history, String? id, int? wantedSeason, int? wantedEpisode,
  ) async {
    final downloads = DownloadStore.instance.bySlug(slug);
    final rawTitle = (history?.title ?? downloads.firstOrNull?.seriesTitle)?.split(' - ').first;
    var detail = await _repo.seriesDetail(slug);
    if (detail == null && rawTitle.isNotBlank) {
      final found = await _searchSlug(rawTitle!, series: true);
      if (found != null) detail = (await _repo.seriesDetail(found))?.withSlug(found);
    }
    detail = detail == null
        ? _offlineSeries(slug, history, downloads)
        : detail.slug.isBlank
        ? detail.withSlug(slug)
        : detail;
    if (detail == null) {
      error = S.current.loadingError;
      return;
    }
    series = detail;
    season = wantedSeason ??
        detail.defaultSeason?.seasonNumber ??
        detail.seasons.firstOrNull?.seasonNumber ??
        1;
    episodes = await _episodesOf(season);
    selected = episodes.firstWhereOrNull((e) => e.id == id) ??
        episodes.firstWhereOrNull((e) => e.episodeNumber == wantedEpisode) ??
        episodes.firstOrNull;
    selectedSeason = season;
    if (args.contentId == null && args.episode == null) await _skipFinished();
  }

  static bool _isFinished(Episode e) => WatchHistoryStore.instance.progressOf(e.id) >= 1;

  /// Moves [selected] on to the first episode that was not watched to the end.
  Future<void> _skipFinished() async {
    if (_index < 0 || !_isFinished(selected!)) return;
    final next = episodes.skip(_index).firstWhereOrNull((e) => !_isFinished(e));
    if (next != null) {
      selected = next;
      return;
    }
    final later = [
      for (final s in series!.seasons) if (s.seasonNumber > season) s.seasonNumber,
    ]..sort();
    for (final number in later) {
      final list = await _episodesOf(number);
      final first = list.firstWhereOrNull((e) => !_isFinished(e));
      if (list.isEmpty) return;
      if (first == null) continue;
      season = selectedSeason = number;
      episodes = list;
      selected = first;
      return;
    }
  }

  /// Catches up with what was watched in another player.
  Future<void> followHistory() async {
    final d = series;
    final last = d == null
        ? null
        : WatchHistoryStore.instance.value.firstWhereOrNull(
            (i) => i.contentType == 'episode' && i.slug == d.slug);
    if (last != null) {
      await selectSeason(last.seasonNumber ?? season);
      final watched = episodes.firstWhereOrNull((e) => e.id == last.contentId);
      if (_disposed || watched == null) return;
      selected = watched;
      selectedSeason = season;
      await _skipFinished();
    }
    notifyListeners();
  }

  SeriesDetail? _offlineSeries(
    String slug, WatchHistoryItem? h, List<DownloadItem> downloads) {
    final local = DownloadStore.instance.playableEpisodes(slug);
    if (local.isNotEmpty) {
      final first = local.first;
      final numbers = {for (final d in local) d.seasonNumber ?? 1};
      return SeriesDetail(
        id: slug, slug: slug,
        title: first.seriesTitle ?? first.title.split(' - ').first,
        overview: first.overview,
        posterPath: first.posterImage, backdropPath: first.backdropImage,
        numberOfSeasons: numbers.length, numberOfEpisodes: local.length,
        voteAverage: first.rating, firstAirDate: first.year,
        seasons: [for (final n in numbers) Season(seasonNumber: n)],
      );
    }
    if (h == null) return null;
    final n = h.seasonNumber ?? 1;
    final only = Season(seasonNumber: n, episodes: [
      Episode(
        id: h.contentId, episodeNumber: h.episodeNumber ?? 1,
        name: h.episodeTitle?.substringAfter(': ') ?? h.title, stillPath: h.backdropUrl),
    ]);
    return SeriesDetail(
      id: slug, slug: slug, title: h.title,
      posterPath: h.posterUrl, backdropPath: h.backdropUrl,
      seasons: [only], defaultSeason: only);
  }

  Future<List<Episode>> _episodesOf(int number) async {
    final detail = series!;
    final ds = detail.defaultSeason;
    if (ds != null && ds.seasonNumber == number && ds.episodes.isNotEmpty) return ds.episodes;
    final r = await _repo.episodeDetail(detail.slug, number, 1);
    final online = r?.season?.episodes ?? const <Episode>[];
    if (online.isNotEmpty) return online;
    return [
      for (final d in DownloadStore.instance.playableEpisodes(detail.slug))
        if ((d.seasonNumber ?? 1) == number) d.toEpisode(),
    ];
  }

  Future<void> selectSeason(int number) async {
    if (number == season && episodes.isNotEmpty) return;
    final request = ++_episodesRequest;
    season = number;
    episodes = const [];
    loadingEpisodes = true;
    notifyListeners();
    final list = await _episodesOf(number);
    if (request != _episodesRequest || _disposed) return;
    episodes = list;
    loadingEpisodes = false;
    if (selected == null) {
      selected = list.firstOrNull;
      selectedSeason = number;
    }
    notifyListeners();
  }

  /// Auto-play and the media controls move on without going through here.
  void _followSession() {
    final t = session.target;
    if (series == null || t == null || !t.isEpisode || t.contentId == selected?.id) return;
    final inList = episodes.firstWhereOrNull((e) => e.id == t.contentId);
    if (inList != null) {
      selected = inList;
      selectedSeason = season;
      notifyListeners();
    } else if (t.season != null && t.season != season && !loadingEpisodes) {
      selectSeason(t.season!).then((_) => _followSession());
    }
  }

  // Movie ------------------------------------------------------------------

  Future<void> _loadMovie(String slug, WatchHistoryItem? h, DownloadItem? d) async {
    var detail = await _repo.movieDetail(slug);
    final rawTitle = h?.title ?? d?.title;
    if (detail == null && rawTitle.isNotBlank) {
      final found = await _searchSlug(SubdlTitleCleaner.clean(rawTitle!).title, series: false);
      if (found != null) detail = (await _repo.movieDetail(found))?.withSlug(found);
    }
    if (detail == null && d != null) {
      detail = MovieDetail(
        id: d.contentId, title: d.title, slug: slug, overview: d.overview,
        posterPath: d.posterImage, backdropPath: d.backdropImage,
        releaseDate: d.year, runtime: d.runtimeMin, voteAverage: d.rating,
        quality: d.qualityLabel);
    }
    if (detail == null && h != null) {
      detail = MovieDetail(
        id: h.contentId, title: h.title, slug: slug,
        posterPath: h.posterUrl, backdropPath: h.backdropUrl);
    }
    if (detail == null) {
      error = S.current.loadingError;
      return;
    }
    movie = detail.slug.isBlank ? detail.withSlug(slug) : detail;
  }

  Future<String?> _searchSlug(String query, {required bool series}) async {
    try {
      final r = await _repo.search(query);
      final same = r.where((i) => i.isSeries == series && i.slug.isNotBlank);
      return (same.firstWhereOrNull((i) => i.title.equalsIgnoreCase(query)) ?? same.firstOrNull)
          ?.slug;
    } catch (_) {
      return null;
    }
  }

  // Playback ---------------------------------------------------------------

  PlaybackTarget _episodeTarget(Episode e, int season) => PlaybackTarget.episode(
    seriesTitle: series!.title, seriesSlug: series!.slug, season: season, episode: e,
    posterUrl: series!.posterUrl, backdropUrl: series!.backdropUrl);

  void playEpisode(Episode e) {
    selectedSeason = season;
    _playEpisode(e);
  }

  void _playEpisode(Episode e) {
    final busy = session.target?.contentId == e.id && session.error == null;
    selected = e;
    notifyListeners();
    if (!busy) session.play(_episodeTarget(e, selectedSeason));
  }

  PlaybackTarget? get _currentTarget => switch ((movie, selected)) {
    (_, final e?) when series != null => _episodeTarget(e, selectedSeason),
    (final m?, _) => PlaybackTarget(
      contentId: m.id, contentType: 'movie', title: m.title, slug: m.slug,
      posterUrl: m.posterUrl, backdropUrl: m.backdropUrl),
    _ => null,
  };

  void playCurrent() {
    final t = _currentTarget;
    if (t == null || session.target?.contentId == t.contentId && session.error == null) return;
    session.play(t);
  }

  int get _index => episodes.indexWhere((e) => e.id == selected?.id);
  Episode? get previousEpisode => _index > 0 ? episodes[_index - 1] : null;

  // Downloads --------------------------------------------------------------

  void downloadMovie() {
    final m = movie;
    if (m == null) return;
    DownloadManager.instance.enqueue(DownloadItem(
      contentId: m.id, contentType: 'movie', slug: m.slug, title: m.title,
      overview: m.overview, year: m.releaseDate?.split('-').first,
      rating: m.voteAverage, runtimeMin: m.runtime,
      posterUrl: m.posterUrl, backdropUrl: m.backdropUrl,
      createdAt: DateTime.now().millisecondsSinceEpoch));
  }

  void downloadEpisode(Episode e, [int? ofSeason]) {
    final d = series;
    if (d == null) return;
    final season = ofSeason ?? this.season;
    final t = _episodeTarget(e, season);
    DownloadManager.instance.enqueue(DownloadItem(
      contentId: e.id, contentType: 'episode', slug: d.slug, title: t.title,
      seriesTitle: d.title, episodeTitle: t.episodeTitle,
      seasonNumber: season, episodeNumber: e.episodeNumber,
      overview: e.overview.orNull ?? d.overview,
      year: d.firstAirDate?.split('-').first, rating: e.voteAverage ?? d.voteAverage,
      runtimeMin: e.runtime,
      posterUrl: e.stillUrl.orNull ?? d.posterUrl, backdropUrl: d.backdropUrl,
      createdAt: DateTime.now().millisecondsSinceEpoch));
  }

  void downloadAll() {
    // The queue is served oldest first, so enqueue in viewing order.
    for (final e in episodes) {
      final existing = DownloadStore.instance.byId(e.id);
      if (existing == null || !(existing.isPlayableOffline || existing.isActive)) {
        downloadEpisode(e);
      }
    }
  }
}
