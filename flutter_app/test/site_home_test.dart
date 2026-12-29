import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/repository/idlix_repository.dart';
import 'package:idlix/core/util/json.dart';
import 'package:idlix/features/feed_rows.dart';
import 'package:idlix/features/home_feed.dart';
import 'package:idlix/features/site_home.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/detail_controller.dart';

import 'support.dart';

Json _title(String id, [String type = 'movie']) =>
    {'id': id, 'title': id, 'slug': id, 'contentType': type};

class _Site implements IdlixRepository {
  bool collectionsFail = false;
  final asked = <String>[];

  @override
  Future<Json> homepage() async => {
    'above': [
      {'type': 'featured', 'data': [
        {'contentType': 'tv_series', 'backdropOverride': '/own.jpg',
          'content': {'id': 'star', 'title': 'Star', 'slug': 'star', 'backdropPath': '/b.jpg'}},
      ]},
      {'type': 'custom', 'title': 'Christmas Movies', 'data': [_title('elf')],
        'movieTheme': {'key': 'christmas', 'titleEn': 'Christmas Movies', 'titleId': 'Film Natal'}},
      {'type': 'trending', 'title': 'Trending Now', 'data': [_title('hot')]},
      {'type': 'custom', 'title': 'Empty', 'data': []},
    ],
    'below': [
      {'type': 'network', 'title': 'Network Originals', 'initialNetwork': 'hbo',
        'data': [_title('dragons', 'tv_series')],
        'networks': [
          {'slug': 'netflix', 'label': 'Netflix', 'color': '#E50914'},
          {'slug': 'hbo', 'label': 'HBO', 'color': null},
        ]},
      {'type': 'collection', 'title': 'Collections', 'initialCollection': 'japanese-drama',
        'data': [_title('tokyo', 'tv_series')]},
      {'type': 'tmdb_trending', 'title': '', 'data': [_title('hot')]},
      {'type': 'brand_new', 'title': 'Something New', 'data': [_title('new'), {'odd': true}]},
      {'type': 'latest_episodes', 'title': 'Recently Added Episodes', 'data': [
        {'id': 'e10', 'name': 'Episode 10', 'episodeNumber': 10, 'season': {'seasonNumber': 2},
          'series': {'title': 'Case', 'slug': 'case', 'posterPath': '/c.jpg'}},
        {'id': 'e9', 'name': 'Episode 9', 'episodeNumber': 9, 'season': {'seasonNumber': 2},
          'series': {'title': 'Case', 'slug': 'case', 'posterPath': '/c.jpg'}},
      ]},
    ],
  };

  @override
  Future<List<Json>> collections() async => collectionsFail
      ? throw StateError('offline')
      : [{'slug': 'marvel', 'title': 'Marvel', 'backdropPath': '/m.jpg'}];

  @override
  Future<MediaPage> collection(String slug) async {
    asked.add('collection $slug');
    return const MediaPage();
  }

  @override
  Future<MediaPage> movies({int page = 1, String? sort, String? genre, String? theme}) async {
    asked.add('movies $page $sort $theme');
    return const MediaPage();
  }

  @override
  Future<MediaPage> browse({
    int page = 1, String? network, String? genre, String? excludeGenre,
    String? country, String? language, String? year, String sort = 'latest',
  }) async {
    asked.add('browse $page $network $genre $excludeGenre $country $language');
    return const MediaPage();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(resetStores);
  final s = S.current;

  test('the website decides which rows there are', () async {
    final site = _Site();
    final home = await SiteHome.load(site);
    expect(home.featured.single.backdropPath, '/own.jpg');
    expect(home.above.map((r) => r.title), ['Christmas Movies', s.trendingNow]);
    expect(home.below.map((r) => r.title), [
      s.networkOriginals('HBO'), s.networks, s.category('japanese-drama'), s.collections,
      'Something New', s.addedEpisodes,
    ]);
    expect(home.below[1].tiles.map((t) => t.color?.toARGB32()), [0xFFE50914, null]);
    expect(home.below[4].items.map((m) => m.id), ['new']);
  });

  test('rows and tiles open the full list behind them', () async {
    final site = _Site();
    final home = await SiteHome.load(site);
    await home.above[0].more!.load(2);
    await home.below[0].more!.load(1);
    await home.below[1].tiles[0].listing.load(3);
    await home.below[2].more!.load(1);
    await home.below[3].tiles[0].listing.load(1);
    expect(site.asked, [
      'movies 2 curated christmas', 'browse 1 hbo null null null null',
      'browse 3 netflix null null null null', 'browse 1 null drama animation JP ja',
      'collection marvel',
    ]);
  });

  test('no two rows show the same titles', () {
    for (final rows in [mobileHomeRows(), tvHomeRows(), tvMovieRows(), tvSeriesRows()]) {
      final asked = [
        for (final r in rows)
          if (r.load == null && r.site == null)
            (r.series, r.sort == 'popularity' ? 'popular' : 'newest', r.genre),
      ];
      expect(asked.toSet().length, asked.length);
    }
    final popular = [...mobileHomeRows(), ...tvHomeRows()].where((r) => r.title == s.popularMovies);
    expect(popular.map((r) => r.sort).toSet(), {'popularity'});
  });

  test('a series with added episodes is shown once, and opens at the newest', () async {
    final episode = (await SiteHome.load(_Site())).below.last.items.single;
    expect((episode.title, episode.badge), ('Case', 'S2 E10'));
    final args = DetailArgs.media(episode);
    expect((args.contentType, args.slug, args.contentId, args.season, args.episode),
      ('series', 'case', 'e10', 2, 10));
  });

  test('home does without collections, or without the website rows', () async {
    final site = _Site()..collectionsFail = true;
    expect((await SiteHome.load(site)).below.map((r) => r.title), isNot(contains(s.collections)));
    final f = HomeFeed(
      [FeedRow.site('Trending', (h) => h.above), const FeedRow('Films', false)],
      site: () async => throw StateError('offline'),
      movies: ({int page = 1, String? sort, String? genre}) async =>
          MediaPage(items: titles('m$page-', 2)));
    addTearDown(f.dispose);
    await f.load();
    expect((f.content.map((r) => r.title).join(), f.error), ('Films', null));
    expect((await f.content.single.more!.load(2)).items.first.id, 'm2-1');
  });
}
