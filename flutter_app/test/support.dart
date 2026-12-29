import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/comment.dart';
import 'package:idlix/core/repository/idlix_repository.dart';
import 'package:idlix/core/repository/my_list.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/player_appearance_store.dart';
import 'package:idlix/core/store/player_settings_store.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/core/store/recent_searches.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/playback/head_start.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_my_list_api.dart';

/// What the app asked for before the viewer pressed Play.
final headStarts = <String>[];

Future<void> resetStores() async {
  headStarts.clear();
  HeadStart.ask = (type, id) async => headStarts.add('$type $id');
  SharedPreferences.setMockInitialValues({});
  await Prefs.init();
  await Prefs.instance.clear();
  WatchHistoryStore.instance.useAccount(null);
  PlayerSettingsStore.instance.load();
  PlayerAppearanceStore.instance.load();
  RecentSearches.instance.load();
}

/// Signs in to an account whose lists are [api] and [favourites].
void useMyList(FakeMyListApi api, {FakeMyListApi? favourites}) {
  final lists = [
    MyList.instance = MyList(api: api),
    Favourites.instance = Favourites(api: favourites ?? FakeMyListApi()),
  ];
  for (final list in lists) {
    list.start();
  }
  AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u', username: 'u'));
  addTearDown(() {
    AuthSessionStore.instance.setGuest();
    for (final list in lists) {
      list.dispose();
    }
    MyList.instance = MyList();
    Favourites.instance = Favourites();
  });
}

/// Knows what the search page asks for, and remembers which titles were asked for.
class SearchRepository implements IdlixRepository {
  bool failing = false;
  int found = 3, topLoads = 0;
  final browsed = <String>[];

  T _answer<T>(T value) => failing ? throw Exception('offline') : value;

  @override
  Future<List<String>> topSearches() async {
    topLoads++;
    return _answer(['harry potter', 'dune', 'thor']);
  }
  @override
  Future<List<FilterChoice>> years() async =>
      _answer([for (var y = 2026; y > 1960; y--) FilterChoice('$y', '$y')]);
  @override
  Future<List<FilterChoice>> countries() async => _answer(const [
    FilterChoice('GB', 'United Kingdom'), FilterChoice('XX', 'Atlantis'),
    FilterChoice('KR', 'South Korea'),
  ]);
  @override
  Future<List<FilterChoice>> networks() async =>
      _answer(const [FilterChoice('netflix', 'Netflix'), FilterChoice('hbo', 'HBO')]);
  @override
  Future<MediaPage> browse({
    int page = 1, String? network, String? genre, String? excludeGenre,
    String? country, String? language, String? year, String sort = 'latest',
  }) async {
    browsed.add('$sort $year $country $network');
    return _answer(MediaPage(items: titles('Match', found)));
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Tells the story of every title, and remembers which were asked for.
class StoryRepository implements IdlixRepository {
  Duration delay = Duration.zero;
  bool known = true;
  final asked = <String>[];

  Future<T?> _answer<T>(String name, T detail) async {
    asked.add(name);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return known ? detail : null;
  }

  @override
  Future<MovieDetail?> movieDetail(String slug) => _answer(slug, MovieDetail(
    title: slug, overview: 'Story of $slug', releaseDate: '2020-01-01', runtime: 90,
    genres: const [Genre(name: 'Drama')]));
  @override
  Future<SeriesDetail?> seriesDetail(String slug) => _answer('series $slug', SeriesDetail(
    title: slug, overview: 'Story of $slug', firstAirDate: '2021-01-01', numberOfSeasons: 2));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Knows one film.
class FilmRepository implements IdlixRepository {
  @override
  Future<MovieDetail?> movieDetail(String slug) async =>
      MovieDetail(id: 'f', title: 'Film', slug: slug);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Collects the links that are opened instead; only the first [works] succeed.
List<String> catchLinks(WidgetTester t, {int works = 1}) {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final opened = <String>[];
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
    opened.add((call.arguments as Map)['url'] as String);
    return opened.length <= works;
  });
  addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  return opened;
}

/// Stands in for the system's web view and lets a test speak for the page.
class FakeWebView extends WebViewPlatform {
  FakeWebView() { WebViewPlatform.instance = this; }

  final scripts = <String>[];
  String? html, address;
  late void Function(JavaScriptMessage) _receive;
  late NavigationRequestCallback navigate;

  void say(String message) => _receive(JavaScriptMessage(message: message));

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params) => _FakeController(this, params);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params) => _FakeNavigation(this, params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params) => _FakeWidget(params);
}

class _FakeController extends PlatformWebViewController {
  _FakeController(this.view, super.params) : super.implementation();
  final FakeWebView view;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async =>
      view._receive = params.onMessageReceived;
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    view.html = html;
    view.address = baseUrl;
  }
  @override
  Future<void> loadRequest(LoadRequestParams params) async => view.address = '${params.uri}';
  @override
  Future<void> runJavaScript(String script) async => view.scripts.add(script);
}

class _FakeNavigation extends PlatformNavigationDelegate {
  _FakeNavigation(this.view, super.params) : super.implementation();
  final FakeWebView view;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback callback) async =>
      view.navigate = callback;
  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback callback) async {}
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {}
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// Knows one series, with [perSeason] episodes in each of two seasons.
class SeriesRepository implements IdlixRepository {
  static const perSeason = 3;

  static List<Episode> _episodes(int season) => [
    for (var i = 1; i <= perSeason; i++)
      Episode(id: 's${season}e$i', episodeNumber: i, name: 'Part $i', runtime: 40,
        airDate: '2026-12-0$i', voteAverage: '8.0'),
  ];

  @override
  Future<SeriesDetail?> seriesDetail(String slug) async => SeriesDetail(
    id: 'x', title: 'Show', slug: slug, tagline: 'Trust no one.', creators: const [Person('Ana', 7), Person('Ben')],
    genres: const [Genre(name: 'Drama', slug: 'drama'), Genre(name: 'Old')],
    cast: const [CastMember(name: 'Cleo', character: 'Queen', personId: 9), CastMember(name: 'Dan')],
    trailerUrl: 'https://www.youtube.com/watch?v=abc', numberOfSeasons: 2,
    country: 'KR', language: 'ko', status: 'Returning Series', firstAirDate: '2026-12-01',
    overview: 'A long story. ' * 30,
    seasons: const [Season(seasonNumber: 2), Season()],
    defaultSeason: Season(episodes: _episodes(1)));

  @override
  Future<EpisodeResponse?> episodeDetail(String slug, int season, int episode) async =>
      EpisodeResponse(season: Season(seasonNumber: season, episodes: _episodes(season)));

  @override
  Future<MediaPage> browse({
    int page = 1, String? network, String? genre, String? excludeGenre,
    String? country, String? language, String? year, String sort = 'latest',
  }) async => MediaPage(items: titles('Genre $genre', 3));

  @override
  Future<MediaPage> person(int id, {required bool madeFirst}) async =>
      MediaPage(items: titles('${madeFirst ? 'By' : 'With'} $id', 3));

  @override
  Future<List<MediaItem>> related(String slug, {required bool series}) async =>
      titles('Like', 12, type: 'tv_series');

  @override
  Future<TitleCounts> counts(String id, {required bool series}) async =>
      const TitleCounts(saved: 2600, favourites: 12);

  @override
  Future<Map<String, int>> ranks({required bool series}) async => {'x': 3};

  /// Two pages for the series, one for an episode, and no reviews.
  @override
  Future<CommentPage> comments({
    required String type, required String id, required String sort,
    required bool reviewsOnly, required int limit, String? after,
  }) async {
    if (reviewsOnly) return const CommentPage(total: 7);
    final about = type == 'episode' ? id : after == null ? 'show' : 'more';
    return CommentPage(
      total: 7, averageRating: 9.1, ratingCount: 2,
      next: type == 'episode' || after != null ? null : 'next',
      comments: [
        Comment(
          id: '$about-1', text: 'About $about, $sort', author: 'Eve', likes: 4, rating: 9,
          createdAt: DateTime.now(), replyCount: 3, replies: const [
            Comment(id: 'r1', text: 'Reply 1', author: 'Finn', role: 'moderator'),
          ]),
        Comment(id: '$about-2', text: 'Long words. ' * 60, author: 'Gus'),
      ]);
  }

  @override
  Future<List<Comment>> replies(String id, {required List<String> except}) async => const [
    Comment(id: 'r1', text: 'Reply 1', author: 'Finn'),
    Comment(id: 'r2', text: 'Reply 2', author: 'Eve'),
    Comment(id: 'r3', text: 'Reply 3', author: 'Hal', replyTo: 'Eve'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Puts an episode of [SeriesRepository] in the history, [percent] watched.
void watch(int season, int episode, int percent) {
  final id = 's${season}e$episode';
  WatchHistoryStore.instance
    ..recordStart(
      contentId: id, contentType: 'episode', title: 'Show', slug: 'show',
      seasonNumber: season, episodeNumber: episode)
    ..updateProgress(id, 2400000 * percent ~/ 100, 2400000);
}

List<MediaItem> titles(String prefix, int n, {String type = 'movie'}) => [
  for (var i = 1; i <= n; i++)
    MediaItem(
      id: '$prefix$i', title: '$prefix $i', slug: '$prefix-$i', contentType: type,
      voteAverage: '7.5', quality: 'HD'),
];
