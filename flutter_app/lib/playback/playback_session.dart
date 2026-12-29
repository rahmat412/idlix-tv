import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/models/playback.dart';
import '../core/models/subdl.dart';
import '../core/net/api_client.dart';
import '../core/player/player_helpers.dart';
import '../core/repository/idlix_repository.dart';
import '../core/repository/subdl_repository.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/store/watch_history_store.dart';
import '../core/util/locale_helper.dart';
import '../core/util/subdl_title_cleaner.dart';
import '../core/util/text.dart';
import '../downloads/download_item.dart';
import '../downloads/download_store.dart';
import '../l10n/strings.dart';
import 'episode_browser.dart';
import 'head_start.dart';

/// Something the viewer asked to play.
class PlaybackTarget {
  const PlaybackTarget({
    required this.contentId,
    required this.contentType,
    required this.title,
    this.slug,
    this.posterUrl,
    this.backdropUrl,
    this.historyTitle,
    this.episodeTitle,
    this.season,
    this.episode,
  });

  factory PlaybackTarget.episode({
    required String seriesTitle,
    required String seriesSlug,
    required int season,
    required Episode episode,
    String? posterUrl,
    String? backdropUrl,
  }) {
    final label = 'S${season}E${episode.episodeNumber}: ${episode.name}';
    return PlaybackTarget(
      contentId: episode.id,
      contentType: 'episode',
      title: '$seriesTitle - $label',
      historyTitle: seriesTitle,
      episodeTitle: label,
      slug: seriesSlug,
      posterUrl: posterUrl,
      backdropUrl: episode.stillUrl.orNull ?? backdropUrl,
      season: season,
      episode: episode.episodeNumber,
    );
  }

  final String contentId, contentType, title;
  final String? slug, posterUrl, backdropUrl, historyTitle, episodeTitle;
  final int? season, episode;

  bool get isEpisode => contentType == 'episode';
}

class NextEpisode {
  const NextEpisode({
    required this.episode,
    required this.season,
    required this.seriesTitle,
    required this.seriesSlug,
    this.posterUrl,
    this.backdropUrl,
  });
  final Episode episode;
  final int season;
  final String seriesTitle, seriesSlug;
  final String? posterUrl, backdropUrl;

  PlaybackTarget get target => PlaybackTarget.episode(
    seriesTitle: seriesTitle,
    seriesSlug: seriesSlug,
    season: season,
    episode: episode,
    posterUrl: posterUrl,
    backdropUrl: backdropUrl,
  );
}

/// The network calls a session makes; replaced in tests.
class PlaybackSources {
  PlaybackSources({
    Future<ResolvedPlayback> Function(
      PlaybackTarget target,
      void Function(int seconds) onCountdown,
      VerificationHandler onVerification,
      CancelToken cancel,
    )? resolve,
    Future<SeriesDetail?> Function(String slug)? seriesDetail,
    Future<EpisodeResponse?> Function(String slug, int season, int episode)? episodeDetail,
    Future<SubdlSearchResult> Function(SubdlQuery query)? searchSubdl,
    Future<SubtitleTrack?> Function(SubdlSubtitle sub)? downloadSubdl,
    this.findSubtitle = _findSubtitle,
  }) : resolve = resolve ??
           ((t, countdown, verify, cancel) => IdlixRepository.instance.resolveStream(
             contentType: t.contentType,
             contentId: t.contentId,
             contentTitle: t.title,
             onCountdown: countdown,
             onVerification: verify,
             cancel: cancel,
           )),
       seriesDetail = seriesDetail ?? IdlixRepository.instance.seriesDetail,
       episodeDetail = episodeDetail ?? IdlixRepository.instance.episodeDetail,
       searchSubdl = searchSubdl ?? SubdlRepository.instance.search,
       downloadSubdl = downloadSubdl ?? SubdlRepository.instance.download;

  final Future<ResolvedPlayback> Function(
    PlaybackTarget, void Function(int), VerificationHandler, CancelToken) resolve;
  final Future<SeriesDetail?> Function(String) seriesDetail;
  final Future<EpisodeResponse?> Function(String, int, int) episodeDetail;
  final Future<SubdlSearchResult> Function(SubdlQuery) searchSubdl;
  final Future<SubtitleTrack?> Function(SubdlSubtitle) downloadSubdl;
  final Future<SubtitleTrack?> Function(PlaybackTarget, String language) findSubtitle;

  static Future<SubtitleTrack?> _findSubtitle(PlaybackTarget t, String language) =>
      SubdlRepository.instance.fetchForLanguage(
        title: t.title, type: t.isEpisode ? 'tv' : 'movie', lang: language);
}

/// Resolves what to play and tracks its subtitles and next episode. The
/// player engine watches [stream] and does the actual playback.
class PlaybackSession extends ChangeNotifier {
  PlaybackSession({PlaybackSources? sources}) : sources = sources ?? PlaybackSources() {
    subdl = SubdlSearch._(this);
  }

  final PlaybackSources sources;
  late final SubdlSearch subdl;
  late final episodes = EpisodeBrowser(this);

  PlaybackTarget? target;
  bool loading = false;
  bool offline = false;
  int countdown = 0;

  /// What [countdown] started at.
  int countdownFrom = 1;
  String? error;
  ResolvedPlayback? stream;
  int startPositionMs = 0;

  /// Changes whenever a different video has to be opened, but not when [stream]
  /// only got a newer address.
  int streamId = 0;
  Future<String?>? _renewal;

  /// A newer address is on its way while playback goes on.
  bool get renewing => _renewal != null;

  /// Replaced in tests.
  static DateTime Function() now = DateTime.now;

  /// How long ago the current address was handed out.
  Duration get addressAge {
    final issued = offline ? null : stream?.issuedAt;
    return issued == null ? Duration.zero : now().difference(issued);
  }

  NextEpisode? next;
  bool nextDismissed = false;

  SubtitleTrack? subtitle;
  bool subtitleEnabled = true;

  VerificationChallenge? challenge;
  Completer<String?>? _challengeAnswer;
  CancelToken _cancel = CancelToken();
  bool _disposed = false;

  bool get isIdle => target == null;
  SubtitleTrack? get activeSubtitle => subtitleEnabled ? subtitle : null;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void _abort() {
    _cancel.cancel();
    _renewal = null;
    final open = target;
    if (open != null) WatchHistorySync.instance.closed(open.contentId);
    answerChallenge(null);
  }

  /// With [samePlace] it goes on where this device stopped, without asking the
  /// account; [fromStart] ignores both.
  Future<void> play(
    PlaybackTarget t, {bool samePlace = false, bool fromStart = false}) async {
    _abort();
    final cancel = _cancel = CancelToken();
    final history = WatchHistoryStore.instance;
    target = t;
    loading = true;
    offline = false;
    countdown = 0;
    error = null;
    stream = null;
    next = null;
    nextDismissed = false;
    _nextPrepared = false;
    subtitle = null;
    subdl._reset();
    startPositionMs = fromStart ? 0 : history.savedPosition(t.contentId);
    final sync = WatchHistorySync.instance..opened(t.contentId);
    final resume = fromStart || samePlace && startPositionMs > 0
        ? null
        : sync.resumePosition(t.contentType, t.contentId);
    history.recordStart(
      contentId: t.contentId,
      contentType: t.contentType,
      title: t.historyTitle ?? t.title,
      posterUrl: t.posterUrl,
      backdropUrl: t.backdropUrl,
      slug: t.slug,
      episodeTitle: t.episodeTitle,
      seasonNumber: t.season,
      episodeNumber: t.episode,
    );
    notifyListeners();
    if (t.isEpisode && t.slug.isNotBlank) unawaited(_resolveNext(t, cancel));

    final local = _offlineCopy(t);
    if (local != null) {
      _ready(local, isOffline: true);
      return;
    }
    try {
      final resolved = await sources.resolve(
        t,
        (seconds) {
          if (cancel.isCancelled) return;
          if (countdown == 0 && seconds > 0) countdownFrom = seconds;
          countdown = seconds;
          notifyListeners();
        },
        (c) => _verify(c, cancel),
        cancel,
      );
      final position = resume == null ? startPositionMs : await resume;
      if (cancel.isCancelled) return;
      startPositionMs = position;
      _ready(resolved);
      unawaited(_addPreferredSubtitle(t, cancel));
    } on CancelledException {
      // Superseded by another title, or the player was closed.
    } catch (e) {
      if (cancel.isCancelled) return;
      loading = false;
      error = switch (e) {
        PlaybackException(:final message) => message,
        HttpStatusException(:final status) => 'HTTP $status',
        IOException() => S.current.unableToConnect,
        _ => S.current.loadingError,
      };
      notifyListeners();
    }
  }

  void _ready(ResolvedPlayback s, {bool isOffline = false}) {
    stream = s.issuedAt == null ? s.withAddress(s.hlsMasterUrl, now()) : s;
    streamId++;
    offline = isOffline;
    loading = false;
    subtitle = SubtitleTrack.pickDefault(s.subtitles, LocaleHelper.preferredLanguage);
    subtitleEnabled = subtitle != null;
    notifyListeners();
  }

  static ResolvedPlayback? _offlineCopy(PlaybackTarget t) => findPlayableOffline(
    DownloadStore.instance.value,
    contentId: t.contentId,
    contentType: t.contentType,
    slug: t.slug,
    seasonNumber: t.season,
    episodeNumber: t.episode,
  )?.toPlayback();

  /// Resolves again from scratch: the stream URL may have expired.
  Future<void> retry() async {
    final t = target;
    if (t == null) return;
    IdlixRepository.clearPlaybackCache();
    await play(t, samePlace: true);
  }

  /// Gets a newer address for the video that is playing, without interrupting it.
  /// Null when that did not work; the old address may still be good for a while.
  Future<String?> renewAddress() {
    final running = _renewal;
    if (running != null) return running;
    late final Future<String?> renewal;
    return _renewal = renewal = _renewAddress().whenComplete(() {
      if (identical(_renewal, renewal)) _renewal = null;
      notifyListeners();
    });
  }

  Future<String?> _renewAddress() async {
    final t = target;
    final cancel = _cancel;
    if (t == null || stream == null || offline) return null;
    await null; // [renewing] has to be set before a check is asked for.
    IdlixRepository.clearPlaybackCache();
    try {
      final fresh = await sources.resolve(t, (_) {}, (c) => _verify(c, cancel), cancel);
      final current = stream;
      if (cancel.isCancelled || current == null || fresh.hlsMasterUrl.isBlank) return null;
      stream = current.renewedBy(fresh, fresh.issuedAt ?? now());
      return fresh.hlsMasterUrl;
    } catch (e) {
      debugPrint('Address not renewed: ${e.runtimeType}');
      return null;
    }
  }

  void stop() {
    _abort();
    target = null;
    stream = null;
    loading = false;
    error = null;
    next = null;
    subtitle = null;
    subdl._reset();
    notifyListeners();
  }

  void playbackFailed(String message) {
    error = message;
    stream = null;
    loading = false;
    notifyListeners();
  }

  // Verification -----------------------------------------------------------

  Future<String?> _verify(VerificationChallenge c, CancelToken cancel) {
    if (cancel.isCancelled) return Future.value();
    final answer = _challengeAnswer = Completer<String?>();
    challenge = c;
    notifyListeners();
    return answer.future;
  }

  /// [token] comes from the widget the viewer completed; null means cancelled.
  void answerChallenge(String? token) {
    final answer = _challengeAnswer;
    if (answer == null) return;
    _challengeAnswer = null;
    challenge = null;
    if (!answer.isCompleted) answer.complete(token);
    notifyListeners();
  }

  // Next episode -----------------------------------------------------------

  Future<void> _resolveNext(PlaybackTarget t, CancelToken cancel) async {
    NextEpisode? found;
    try {
      found = await findNextEpisode(sources, t, onSeries: (detail) {
        if (!cancel.isCancelled) episodes.remember(t.slug!, detail);
      });
    } catch (e) {
      debugPrint('Next episode lookup failed: $e');
    }
    if (cancel.isCancelled || found == null) return;
    next = found;
    notifyListeners();
  }

  Future<void> playNext() async {
    final n = next;
    if (n != null) await play(n.target);
  }

  bool _nextPrepared = false;

  /// So that the next episode follows without another wait.
  void prepareNext() {
    final n = next?.target;
    if (n == null || _nextPrepared) return;
    _nextPrepared = true;
    prepare(n);
  }

  static void prepare(PlaybackTarget t) {
    if (_offlineCopy(t) == null) HeadStart.video(t.contentType, t.contentId);
  }

  void dismissNext() {
    nextDismissed = true;
    notifyListeners();
  }

  // Subtitles --------------------------------------------------------------

  void selectSubtitle(SubtitleTrack? track) {
    subtitleEnabled = track != null;
    if (track != null) subtitle = track;
    notifyListeners();
  }

  void toggleSubtitle() {
    if (subtitle == null) {
      subtitle = SubtitleTrack.pickDefault(
        stream?.subtitles ?? const [], LocaleHelper.preferredLanguage);
      subtitleEnabled = subtitle != null;
    } else {
      subtitleEnabled = !subtitleEnabled;
    }
    notifyListeners();
  }

  /// Looks elsewhere when the website has none in the viewer's language.
  Future<void> _addPreferredSubtitle(PlaybackTarget t, CancelToken cancel) async {
    final language = LocaleHelper.preferredLanguage;
    if (stream!.subtitles.any((s) => s.lang.toLowerCase() == language)) return;
    final before = activeSubtitle;
    SubtitleTrack? found;
    try {
      found = await sources.findSubtitle(t, language);
    } catch (e) {
      debugPrint('No subtitle found: ${e.runtimeType}');
    }
    final s = stream;
    if (cancel.isCancelled || found == null || s == null) return;
    // The viewer may have chosen another one meanwhile.
    if (activeSubtitle == before) return _addSubtitle(found);
    stream = s.withSubtitles([...s.subtitles, found]);
    notifyListeners();
  }

  void _addSubtitle(SubtitleTrack track) {
    final s = stream;
    if (s == null) return;
    stream = s.withSubtitles([track, ...s.subtitles.where((t) => t.path != track.path)]);
    subtitle = track;
    subtitleEnabled = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _abort();
    episodes.dispose();
    super.dispose();
  }
}

/// The episode after [t], looking online first and then in the downloads.
Future<NextEpisode?> findNextEpisode(
  PlaybackSources sources, PlaybackTarget t, {void Function(SeriesDetail)? onSeries,
}) async {
  final slug = t.slug!;
  final detail = await sources.seriesDetail(slug);
  if (detail == null) return _nextOffline(t);
  onSeries?.call(detail);

  NextEpisode make(Episode e, int season) => NextEpisode(
    episode: e,
    season: season,
    seriesTitle: detail.title,
    seriesSlug: slug,
    posterUrl: detail.posterUrl,
    backdropUrl: detail.backdropUrl,
  );

  final ds = detail.defaultSeason;
  Future<List<Episode>> load(int season) async => ds != null && ds.seasonNumber == season
      ? ds.episodes
      : (await sources.episodeDetail(slug, season, 1))?.season?.episodes ?? const [];

  int locate(List<Episode> episodes) => episodes.indexWhere((e) => e.id == t.contentId);

  var season = t.season;
  var episodes = const <Episode>[];
  if (ds != null && locate(ds.episodes) >= 0) {
    season = ds.seasonNumber;
    episodes = ds.episodes;
  } else if (season != null) {
    episodes = await load(season);
  } else {
    for (final s in detail.seasons) {
      final candidate = await load(s.seasonNumber);
      if (locate(candidate) >= 0) {
        season = s.seasonNumber;
        episodes = candidate;
        break;
      }
    }
  }
  if (season == null || episodes.isEmpty) return _nextOffline(t);

  var index = locate(episodes);
  if (index < 0) index = episodes.indexWhere((e) => e.episodeNumber == t.episode);
  if (index < 0) return null;
  if (index + 1 < episodes.length) return make(episodes[index + 1], season);

  final later = [
    for (final s in detail.seasons)
      if (s.seasonNumber > season) s.seasonNumber,
  ]..sort();
  if (later.isEmpty) return null;
  final r = await sources.episodeDetail(slug, later.first, 1);
  final first = r?.season?.episodes.firstOrNull ?? r?.episode;
  return first == null ? null : make(first, later.first);
}

NextEpisode? _nextOffline(PlaybackTarget t) {
  final episodes = DownloadStore.instance.playableEpisodes(t.slug!);
  final i = episodes.indexWhere((d) => d.contentId == t.contentId);
  if (i < 0 || i + 1 >= episodes.length) return null;
  final n = episodes[i + 1];
  return NextEpisode(
    episode: n.toEpisode(),
    season: n.seasonNumber ?? 1,
    seriesTitle: n.seriesTitle ?? t.historyTitle ?? '',
    seriesSlug: t.slug!,
    posterUrl: n.posterImage,
    backdropUrl: n.backdropImage,
  );
}

/// What the viewer typed into the manual SubDL search.
class SubdlForm {
  const SubdlForm({this.title = '', this.year = '', this.season = '', this.episode = ''});
  final String title, year, season, episode;
}

/// The SubDL half of the subtitle picker.
class SubdlSearch {
  SubdlSearch._(this._session);
  final PlaybackSession _session;

  List<SubdlSubtitle> results = const [];
  List<SubdlItem> candidates = const [];
  SubdlFailure? failure;
  SubdlQuery? activeQuery;
  bool searching = false;
  bool downloading = false;
  bool searched = false;

  /// A manual query that worked; reused for the following episodes too.
  SubdlForm? override;
  int _generation = 0;

  void _reset() {
    _generation++;
    results = const [];
    candidates = const [];
    failure = null;
    activeQuery = null;
    searching = downloading = searched = false;
  }

  bool get isEpisode => _session.target?.isEpisode ?? false;

  /// Prefill for the manual form.
  SubdlForm get initialForm {
    final t = _session.target;
    if (t == null) return const SubdlForm();
    final cleaned = SubdlTitleCleaner.clean(t.historyTitle ?? t.title);
    return SubdlForm(
      title: override?.title ?? cleaned.title,
      year: override?.year ?? '${cleaned.year ?? ''}',
      season: '${t.season ?? ''}',
      episode: '${t.episode ?? ''}',
    );
  }

  /// Called when the picker opens.
  void ensureSearched() {
    if (!searched && !searching) unawaited(searchCurrent());
  }

  Future<void> searchCurrent() => _run(_query(initialForm));

  Future<bool> searchManual(SubdlForm form) async {
    if (form.title.trim().length < 2) return false;
    if (await _run(_query(form))) override = form;
    _session.notifyListeners();
    return true;
  }

  Future<void> restoreOriginal() {
    override = null;
    return searchCurrent();
  }

  Future<void> selectCandidate(SubdlItem item) => _run(SubdlQuery(
    sdId: item.sdId,
    filmName: item.name,
    year: item.year,
    type: activeQuery?.type ?? 'movie',
    season: activeQuery?.season,
    episode: activeQuery?.episode,
  ));

  static SubdlQuery _query(SubdlForm f) {
    final season = int.tryParse(f.season.trim()), episode = int.tryParse(f.episode.trim());
    return SubdlQuery(
      filmName: f.title.trim(),
      year: int.tryParse(f.year.trim()),
      type: season != null || episode != null ? 'tv' : 'movie',
      season: season,
      episode: episode,
    );
  }

  Future<bool> _run(SubdlQuery query) async {
    final generation = ++_generation;
    activeQuery = query;
    searching = searched = true;
    failure = null;
    results = const [];
    candidates = const [];
    _session.notifyListeners();
    final r = await _session.sources.searchSubdl(query);
    if (generation != _generation) return false;
    searching = false;
    switch (r) {
      case SubdlFound(:final subtitles):
        results = subtitles;
      case SubdlNotFound(candidates: final c):
        // Offering the title that was just tried would loop.
        candidates = query.sdId == null ? c : const [];
      case SubdlFailure():
        failure = r;
    }
    _session.notifyListeners();
    return r is SubdlFound;
  }

  Future<bool> select(SubdlSubtitle sub) async {
    final generation = _generation;
    downloading = true;
    _session.notifyListeners();
    final track = await _session.sources.downloadSubdl(sub);
    if (generation != _generation) return false;
    downloading = false;
    if (track == null) {
      _session.notifyListeners();
      return false;
    }
    _session._addSubtitle(track);
    return true;
  }

  String errorText(SubdlFailure f) => switch (f.reason) {
    SubdlErrorReason.network => S.current.subdlErrorNetwork,
    SubdlErrorReason.invalidKey => S.current.subdlErrorInvalidKey,
    SubdlErrorReason.quota => S.current.subdlErrorQuota,
    _ => S.current.subdlErrorGeneric(f.message ?? '-'),
  };
}

/// `S1E2 — Name`, or the plain title for movies.
String upNextLabel(NextEpisode n) =>
    UpNextQueue.label(n.season, n.episode.episodeNumber, n.episode.name);
