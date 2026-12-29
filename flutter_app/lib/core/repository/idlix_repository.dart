import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/catalog.dart';
import '../models/comment.dart';
import '../models/playback.dart';
import '../net/api_client.dart';
import '../config.dart';
import '../store/auth_session_store.dart';
import '../util/json.dart';
import '../util/locale_helper.dart';
import '../util/text.dart';
import 'playback_gate.dart';
import 'subdl_repository.dart';

class PlaybackException implements Exception {
  const PlaybackException(this.message, {this.isNetwork = false});
  final String message;

  /// Network failures may fall back to a downloaded copy.
  final bool isNetwork;
  @override
  String toString() => message;
}

/// Cooperative cancellation for work Dart cannot abort.
class CancelToken {
  final _completer = Completer<void>();
  bool get isCancelled => _completer.isCompleted;
  Future<void> get whenCancelled => _completer.future;
  void cancel() {
    if (!isCancelled) _completer.complete();
  }

  void throwIfCancelled() {
    if (isCancelled) throw const CancelledException();
  }

  Future<void> delay(Duration d) async {
    await Future.any([Future<void>.delayed(d), whenCancelled]);
    throwIfCancelled();
  }
}

class CancelledException implements Exception {
  const CancelledException();
}

/// Lets the viewer complete a verification; null means they cancelled.
typedef VerificationHandler = Future<String?> Function(VerificationChallenge challenge);

class IdlixRepository {
  IdlixRepository._();
  static final instance = IdlixRepository._();

  /// Well within [ResolvedPlayback.addressLifetime], so there is time left to use it.
  static const _cacheTtl = Duration(minutes: 30);
  static final _cache = <String, (ResolvedPlayback, DateTime)>{};
  static void clearPlaybackCache() => _cache.clear();

  static final _gates = <String, Future<PlaybackGate>>{};
  static String _key(String type, String id) =>
      '${AuthSessionStore.instance.value?.id.orNull ?? 'guest'}:$type:$id';

  static ResolvedPlayback? _cached(String key) {
    final hit = _cache[key];
    return hit != null && DateTime.now().difference(hit.$2) < _cacheTtl ? hit.$1 : null;
  }

  /// Starts the waiting time of a video that the viewer may play next.
  Future<void> prepare(String contentType, String contentId) async {
    final key = _key(contentType, contentId);
    if (_cached(key) != null) return;
    final asked = _gates[key];
    if (asked != null && (await _orNull(() => asked))?.isUsable == true) return;
    final gate = _gates[key] = _openGate(contentType, contentId);
    // A failure is told when the viewer presses Play, by asking again.
    if (await _orNull(() => gate) == null && _gates[key] == gate) _gates.remove(key);
  }

  Future<PlaybackGate> _openGate(String type, String id) async {
    final r = await _api.get(
      _api.url('/api/watch/play-info/${type == 'episode' ? 'episode' : 'movie'}/$id'));
    if (!r.ok) {
      throw PlaybackException(r.errorMessage(
        'Gagal memperoleh info pemutaran (HTTP ${r.status})'));
    }
    final info = PlayInfo.fromJson(r.json);
    if (info.gateToken.isBlank) {
      throw const PlaybackException('Gagal memperoleh token pemutaran');
    }
    // Later POSTs go straight to the mirror that answered; a redirect would
    // turn them into GETs.
    return PlaybackGate(info, r.uri.origin);
  }

  /// Kept until it is used: whoever leaves and comes back goes on waiting.
  Future<PlaybackGate> _gateFor(String type, String id) async {
    final key = _key(type, id);
    final asked = _gates[key];
    final ready = asked == null ? null : await _orNull(() => asked);
    if (ready != null && ready.isUsable) return ready;
    return _gates[key] = _openGate(type, id);
  }

  final _api = ApiClient.instance;

  Future<Json> _getJson(String path, [Map<String, Object?> query = const {}]) async {
    final r = await _api.get(_api.url(path, query));
    if (!r.ok) throw HttpStatusException(r.status);
    return r.json;
  }

  Future<MediaPage> movies({int page = 1, String? sort, String? genre, String? theme}) async =>
      MediaPage.fromJson(await _getJson('/api/movies', {
        'page': page, 'limit': 20, 'sort': sort, 'genre': genre, 'theme': theme,
      }));

  Future<MediaPage> series({int page = 1, String? sort, String? genre}) async => MediaPage.fromJson(
    await _getJson('/api/series', {'page': page, 'limit': 20, 'sort': sort, 'genre': genre}),
    defaultType: 'tv_series',
  );

  /// Films and series together. Only this list can be filtered by network or year.
  Future<MediaPage> browse({
    int page = 1, String? network, String? genre, String? excludeGenre,
    String? country, String? language, String? year, String sort = 'latest',
  }) async => MediaPage.fromJson(await _getJson('/api/browse', {
    'page': page, 'limit': 20, 'sort': sort, 'network': network, 'genre': genre,
    'excludeGenre': excludeGenre, 'country': country, 'language': language, 'year': year,
  }));

  Future<List<FilterChoice>> years() async => _filterChoices(
    'years', (y) => FilterChoice(asString(y), asString(y)));

  Future<List<FilterChoice>> countries() async => _filterChoices(
    'countries', (c) => FilterChoice(asString(c['code']), asString(c['name'])));

  Future<List<FilterChoice>> networks() async => _filterChoices(
    'networks', (n) => FilterChoice(asString(n['slug']), asString(n['label'])));

  Future<List<FilterChoice>> _filterChoices(
    String name, FilterChoice Function(dynamic) read) async {
    final data = (await _getJson('/api/browse/$name'))['data'];
    return [if (data is List) for (final value in data) read(value)];
  }

  /// What people searched for most in the last 24 hours, in order.
  Future<List<String>> topSearches() async {
    final terms = (await _getJson('/api/search/trending'))['trending'];
    return [if (terms is List) for (final t in terms) if (asString(t).isNotEmpty) asString(t)];
  }

  /// The banner and rows of the website's home page.
  Future<Json> homepage() => _getJson('/api/homepage');

  /// Sets of titles that belong together, best known first.
  Future<List<Json>> collections() async =>
      asList((await _getJson('/api/collections/page', {'limit': 20}))['collections'], (c) => c);

  /// All parts of a collection on one page, in the order to watch them.
  Future<MediaPage> collection(String slug) async => MediaPage(items: [
    for (final part in asList(
      (await _getJson('/api/collections/${Uri.encodeComponent(slug)}'))['sections'], (s) => s))
      ...asList(part['items'], MediaItem.fromJson),
  ]);

  /// The ten most watched films and series of the week, in order.
  Future<List<MediaItem>> topTen() async =>
      asList((await _getJson('/api/trending/top'))['data'], MediaItem.fromJson).take(10).toList();

  /// Based on what the signed-in account has watched.
  Future<List<MediaItem>> recommendations() async => asList(
    (await _getJson('/api/watch-progress/recommendations'))['items'], MediaItem.fromJson);

  Future<List<MediaItem>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    return asList((await _getJson('/api/search', {'q': q}))['results'], MediaItem.fromJson);
  }

  /// Null when the title is unknown or the network is down; callers then try
  /// history and downloads.
  Future<MovieDetail?> movieDetail(String slug) =>
      _orNull(() async => MovieDetail.fromJson(await _getJson('/api/movies/$slug')));

  Future<SeriesDetail?> seriesDetail(String slug) =>
      _orNull(() async => SeriesDetail.fromJson(await _getJson('/api/series/$slug')));

  /// Films and series like this one.
  Future<List<MediaItem>> related(String slug, {required bool series}) async => asList(
    (await _getJson('/api/${series ? 'series' : 'movies'}/$slug/related'))['data'],
    MediaItem.fromJson);

  /// Everything one person made or acts in.
  Future<MediaPage> person(int id, {required bool madeFirst}) async =>
      MediaPage.fromPerson(await _getJson('/api/person/$id'), madeFirst: madeFirst);

  Future<TitleCounts> counts(String id, {required bool series}) async =>
      TitleCounts.fromJson(await _getJson('/api/watchlist/counts', {
        'contentType': series ? 'tv_series' : 'movie', 'contentId': id,
      }));

  /// The most watched titles in Indonesia today, by id.
  Future<Map<String, int>> ranks({required bool series}) async => Map.fromEntries(asList(
    (await _getJson('/api/trending/ranks'))[series ? 'tv_series' : 'movie'],
    (r) => MapEntry(asString(r['id']), asInt(r['rank']))));

  /// [after] only works together with the [limit] it was given for.
  Future<CommentPage> comments({
    required String type, required String id, required String sort,
    required bool reviewsOnly, required int limit, String? after,
  }) async => CommentPage.fromJson(await _getJson('/api/comments', {
    'targetType': type, 'targetId': id, 'sort': sort,
    'filter': reviewsOnly ? 'reviews' : 'all', 'limit': limit, 'cursor': after,
  }));

  /// The replies to a comment, oldest first, without those already known.
  Future<List<Comment>> replies(String id, {required List<String> except}) async => asList(
    (await _getJson('/api/comments/$id/replies', {
      'limit': 50, 'order': 'time', 'exclude': except.isEmpty ? null : except.join(','),
    }))['replies'], Comment.fromJson);

  Future<Json> _sent(Future<ApiResponse> answer) async {
    final r = await answer;
    return r.ok ? r.json : throw HttpStatusException(r.status, r.errorMessage(''));
  }

  Future<void> likeComment(String id, {required bool liked}) =>
      _sent(_api.post(_api.url('/api/comments/$id/vote'), {'value': liked ? 1 : 0}));

  /// [nested] when it answers a reply rather than the comment itself.
  Future<Comment> postComment({
    required String type, required String id, required String text,
    int? rating, Comment? replyTo, bool nested = false,
  }) async {
    final answer = await _sent(_api.post(_api.url('/api/comments'), {
      'targetType': type, 'targetId': id, 'parentId': ?replyTo?.id,
      'content': text, 'replyToName': ?replyTo?.author, 'rating': ?rating,
    }));
    final me = AuthSessionStore.instance.value;
    return Comment.fromJson({
      'userId': me?.id, 'displayName': me?.effectiveName, 'avatar': me?.avatar, 'role': me?.role,
      'content': text, 'rating': rating, 'createdAt': DateTime.now().toIso8601String(),
      'depth': replyTo == null ? 0 : nested ? 2 : 1, 'replyToName': replyTo?.author,
      ...withoutNulls(asMap(answer['comment']) ?? asMap(answer['data']) ?? answer),
    });
  }

  Future<void> editComment(String id, String text) =>
      _sent(_api.patch(_api.url('/api/comments/$id'), {'content': text}));

  Future<void> deleteComment(String id) =>
      _sent(_api.delete(_api.url('/api/comments/$id')));

  Future<EpisodeResponse?> episodeDetail(String slug, int season, int episode) => _orNull(
    () async => EpisodeResponse.fromJson(
      await _getJson('/api/series/$slug/season/$season/episode/$episode'),
    ),
  );

  Future<T?> _orNull<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedPlayback> resolveStream({
    required String contentType,
    required String contentId,
    required String contentTitle,
    void Function(int seconds)? onCountdown,
    VerificationHandler? onVerification,
    CancelToken? cancel,
  }) async {
    final token = cancel ?? CancelToken();
    final key = _key(contentType, contentId);
    if (_cached(key) case final hit?) return hit;
    try {
      final resolved = await _resolve(
        contentType, contentId, contentTitle, onCountdown, onVerification, token,
      );
      _cache[key] = (resolved, DateTime.now());
      return resolved;
    } on IOException catch (e) {
      if (e is HttpStatusException) rethrow;
      throw const PlaybackException('Gagal menghubungi server.', isNetwork: true);
    } on TimeoutException {
      throw const PlaybackException('Gagal menghubungi server.', isNetwork: true);
    }
  }

  Future<ResolvedPlayback> _resolve(
    String contentType,
    String contentId,
    String title,
    void Function(int)? onCountdown,
    VerificationHandler? onVerification,
    CancelToken cancel,
  ) async {
    var type = contentType, id = contentId;
    if (contentType == 'tv_series') {
      final s = await seriesDetail(contentId);
      final first = s?.defaultSeason?.episodes.firstOrNull ??
          (s == null || s.seasons.isEmpty
              ? null
              : (await episodeDetail(s.slug, s.seasons.first.seasonNumber, 1))?.episode);
      if (first == null) {
        throw const PlaybackException('Tidak ada episode yang tersedia untuk serial ini.');
      }
      type = 'episode';
      id = first.id;
    }

    // Background callers without a countdown try the one-shot resolver first.
    if (onCountdown == null && !AuthSessionStore.instance.isAuthenticated) {
      try {
        final r = ResolvedPlayback.fromJson(await _getJson('/api/playback/resolve', {
          'contentType': type, 'contentId': id, 'contentTitle': title,
        }));
        if (r.hlsMasterUrl.isNotBlank) return r;
      } catch (_) {}
    }
    cancel.throwIfCancelled();

    final gate = onCountdown == null ? await _openGate(type, id) : await _gateFor(type, id);
    cancel.throwIfCancelled();
    final PlaybackGate(:info, :origin) = gate;
    final did = didFromGateToken(info.gateToken) ?? _api.deviceId;
    _api.cookieJar.upsert(Uri.parse('$origin/'), 'did', did);

    var prompts = 0;
    Future<String> verify(String siteKey, String action) async {
      if (onVerification == null) {
        throw const PlaybackException('Verifikasi keamanan diperlukan.');
      }
      prompts++;
      final t = await onVerification(VerificationChallenge(
        siteKey: siteKey,
        action: action.isBlank ? 'play' : action,
        originUrl: '$origin/',
      ));
      cancel.throwIfCancelled();
      if (t.isBlank) throw const PlaybackException('Verifikasi keamanan dibatalkan.');
      return t!;
    }

    // The viewer can complete the check while the waiting time runs.
    final check = info.verification;
    final checked = check == null || check.siteKey.isBlank
        ? Future<String?>.value()
        : verify(check.siteKey, check.action);
    await Future.wait([gate.countDown(onCountdown, cancel.delay), checked], eagerError: true);
    final verification = await checked;

    if (onCountdown != null) _gates.remove(_key(type, id)); // Starts one video only.
    final claim = await _claim(origin, info, verification, verify, () => prompts, cancel);
    final redeemed = await _redeem(origin, claim);
    cancel.throwIfCancelled();

    final subs = asList(redeemed['subtitles'], SubtitleTrack.fromJson).toList();
    final lang = LocaleHelper.preferredLanguage;
    // A viewer who waits gets it later, from the session.
    if (onCountdown == null && !subs.any((s) => s.lang.toLowerCase() == lang)) {
      final extra = await SubdlRepository.instance.fetchForLanguage(
        title: title, type: type == 'episode' ? 'tv' : 'movie', lang: lang,
      );
      if (extra != null) subs.add(extra);
    }
    return ResolvedPlayback(
      title: claim.title.isBlank ? title : claim.title,
      hlsMasterUrl: asString(redeemed['url']),
      subtitles: subs,
      durationSec: claim.durationSec,
      videoId: claim.videoId,
      viewerTier: claim.viewerTier,
      maxHeight: claim.maxHeight,
      issuedAt: DateTime.now(),
      progressToken: claim.progressToken,
      playbackSessionId: claim.playbackSessionId,
    );
  }

  Future<ClaimResponse> _claim(
    String origin,
    PlayInfo info,
    String? verification,
    Future<String> Function(String, String) verify,
    int Function() prompts,
    CancelToken cancel,
  ) async {
    const retry = Duration(milliseconds: 600);
    final url = Uri.parse('$origin/api/watch/session/claim');
    var failures = 0;
    for (var attempt = 0; attempt < 12; attempt++) {
      cancel.throwIfCancelled();
      final ApiResponse r;
      try {
        r = await _api.post(url, withoutNulls({
          'gateToken': info.gateToken, 'verificationToken': verification,
        }));
      } catch (_) {
        if (++failures >= 3) {
          throw const PlaybackException(
            'Gagal menghubungi server klaim pemutaran.', isNetwork: true);
        }
        await cancel.delay(retry);
        continue;
      }
      if (r.ok) {
        final c = ClaimResponse.fromJson(r.json);
        if (c.kind == 'pentos' && c.claim.isNotBlank) return c;
        await cancel.delay(c.kind == 'pending'
            ? Duration(milliseconds: (c.remainingMs + 125).clamp(250, 5000))
            : retry);
        continue;
      }
      final err = r.error;
      switch (err?.code) {
        case 'VERIFICATION_REQUIRED':
          final siteKey = info.verification?.siteKey.orNull ?? err!.siteKey ?? '';
          if (siteKey.isBlank || prompts() >= 2) {
            throw PlaybackException(r.errorMessage(
              'Verifikasi keamanan diperlukan untuk memutar video.'));
          }
          verification = await verify(siteKey, info.verification?.action ?? 'play');
          continue;
        case 'VERIFICATION_UNAVAILABLE':
          throw PlaybackException(r.errorMessage(
            'Verifikasi pemutaran sedang tidak tersedia. Silakan coba lagi.'));
        case 'PLAYBACK_TITLE_LIMIT':
          throw PlaybackException(r.errorMessage(_limitMessage(err!)));
      }
      final permanent = r.status >= 400 && r.status < 500 && r.status != 429;
      if (permanent || ++failures >= 4) {
        throw PlaybackException(
          r.errorMessage('Gagal mengklaim sesi pemutaran (HTTP ${r.status}).'));
      }
      await cancel.delay(retry);
    }
    throw const PlaybackException('Gagal mengklaim sesi pemutaran. Silakan coba lagi.');
  }

  Future<Json> _redeem(String origin, ClaimResponse claim) async {
    for (final url in redeemCandidates(claim.redeemUrl, origin)) {
      try {
        final r = await _api.post(
          Uri.parse(url),
          {'claim': claim.claim, 'mode': 'browser'},
          headers: {'Origin': origin, HttpHeaders.refererHeader: '$origin/'},
        );
        if (r.ok && asString(r.json['url']).isNotBlank) return r.json;
      } catch (_) {}
    }
    throw const PlaybackException('Gagal mengambil master playlist HLS.');
  }

  static List<String> redeemCandidates(String raw, String origin) {
    final base = origin.replaceFirst(RegExp(r'/+$'), '');
    final url = raw.trim();
    final lower = url.toLowerCase();
    final out = <String>{};
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      if (AppConfig.isBackendHost(Uri.parse(url).host) &&
          url.contains('/watch/') && !url.contains('/api/watch/')) {
        out.add(url.replaceFirst('/watch/', '/api/watch/'));
      }
      out.add(url);
    } else if (url.startsWith('/api/')) {
      out.add('$base$url');
    } else if (url.startsWith('api/')) {
      out.add('$base/$url');
    } else if (url.startsWith('/')) {
      out..add('$base/api$url')..add('$base$url');
    } else if (url.isNotEmpty) {
      out..add('$base/api/$url')..add('$base/$url');
    }
    out
      ..add('$base/api/watch/session/redeem')
      ..add('https://e2e.majorplay.net/api/play');
    return out.toList();
  }

  static String? didFromGateToken(String token) {
    try {
      final payload = utf8.decode(base64Url.decode(base64Url.normalize(token.split('.').first)));
      return RegExp(r'"owner":"d:([^"]+)"').firstMatch(payload)?.group(1);
    } catch (_) {
      return null;
    }
  }

  static String _limitMessage(ApiError e) {
    final wait = e.retryAfter ?? 60;
    return switch (e.scope) {
      'guest' => 'Batas tontonan tamu tercapai. Coba lagi dalam $wait detik.',
      'network' => 'Batas pemutaran jaringan tercapai. Coba lagi dalam $wait detik.',
      'account_daily' => 'Batas pemutaran harian akun tercapai.',
      _ => 'Batas pemutaran tercapai. Silakan coba lagi nanti.',
    };
  }
}
