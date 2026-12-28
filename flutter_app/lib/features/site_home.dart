import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;

import '../core/models/catalog.dart';
import '../core/repository/idlix_repository.dart';
import '../core/util/json.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';

/// Everything behind a row or a tile, page by page.
class Listing {
  const Listing(this.title, this.load);
  final String title;
  final Future<MediaPage> Function(int page) load;
}

/// Opens a network or a collection.
class HomeTile {
  const HomeTile(this.listing, {this.color, this.imageUrl});
  final Listing listing;
  final Color? color;
  final String? imageUrl;
}

/// One row on a home screen: titles, or tiles.
class HomeSection {
  const HomeSection(
    this.title, {this.items = const [], this.tiles = const [], this.ranked = false, this.more});
  final String title;
  final List<MediaItem> items;
  final List<HomeTile> tiles;
  final bool ranked;
  final Listing? more;

  bool get isEmpty => items.isEmpty && tiles.isEmpty;
}

/// The website's own home page. The website decides which rows there are, such
/// as films for the season.
class SiteHome {
  const SiteHome({this.featured = const [], this.above = const [], this.below = const []});
  final List<MediaItem> featured;
  final List<HomeSection> above, below;

  static Future<SiteHome> load([IdlixRepository? repository]) async {
    final repo = repository ?? IdlixRepository.instance;
    final collections = repo.collections().then<List<Json>>((c) => c, onError: (Object e) {
      debugPrint('Collections not loaded: ${e.runtimeType}');
      return const <Json>[];
    });
    final page = await repo.homepage();
    return _Reader(repo, await collections).read(page);
  }
}

/// `(genre, country, language, excluded genre)`, as on the website's own pages.
const _categories = {
  'korean-drama': ('drama', 'KR', 'ko', null),
  'chinese-drama': ('drama', 'CN', 'zh', null),
  'japanese-drama': ('drama', 'JP', 'ja', 'animation'),
  'thai-drama': ('drama', 'TH', 'th', null),
  'anime': ('animation', 'JP', 'ja', null),
};

class _Reader {
  _Reader(this._repo, this._collections);
  final IdlixRepository _repo;
  final List<Json> _collections;
  final _s = S.current;

  SiteHome read(Json page) {
    final above = asList(page['above'], (s) => s), below = asList(page['below'], (s) => s);
    return SiteHome(
      featured: [
        for (final s in above)
          if (s['type'] == 'featured')
            for (final e in asList(s['data'], (e) => e))
              if (asMap(e['content']) case final content?)
                MediaItem.fromJson({
                  ...content,
                  'contentType': e['contentType'],
                  'backdropPath': e['backdropOverride'] ?? content['backdropPath'],
                }),
      ],
      above: _sections(above),
      below: [
        ..._sections(below),
        if (![...above, ...below].any((s) => s['type'] == 'collection')) _collectionTiles(),
      ].where((s) => !s.isEmpty).toList());
  }

  List<HomeSection> _sections(List<Json> sections) =>
      sections.expand(_section).where((s) => !s.isEmpty).toList();

  Iterable<HomeSection> _section(Json s) {
    final items = [
      for (final m in asList(s['data'], s['type'] == 'latest_episodes'
          ? MediaItem.fromEpisode
          : MediaItem.fromJson))
        if (m.title.isNotBlank && m.slug.isNotBlank) m,
    ];
    switch (s['type']) {
      case 'featured':
        return const [];
      case 'trending':
        return [HomeSection(_s.trendingNow, items: items)];
      case 'network':
        return _networks(s, items);
      case 'collection':
        return [_category(s, items), _collectionTiles()];
      case 'latest_movies':
        return [_row(_s.addedMovies, items, (p) => _repo.movies(page: p, sort: 'latest'))];
      case 'latest_series':
        return [_row(_s.addedSeries, items, (p) => _repo.series(page: p, sort: 'latest'))];
      case 'latest_episodes':
        // Whole seasons are often added at once, newest episode first.
        final seen = <String>{};
        return [
          HomeSection(_s.addedEpisodes, items: [for (final m in items) if (seen.add(m.slug)) m]),
        ];
    }
    if (asMap(s['movieTheme']) case final theme?) {
      final key = asString(theme['key']);
      return [
        _row(
          _s.pick(asString(theme['titleEn'], asString(s['title'])),
            asString(theme['titleId'], asString(s['title']))),
          items, (p) => _repo.movies(page: p, sort: 'curated', theme: key)),
      ];
    }
    final title = asString(s['title']).trim();
    return [if (title.isNotEmpty) HomeSection(title, items: items)];
  }

  HomeSection _row(String title, List<MediaItem> items, Future<MediaPage> Function(int) load) =>
      HomeSection(title, items: items, more: Listing(title, load));

  Iterable<HomeSection> _networks(Json s, List<MediaItem> items) {
    final tiles = <String, HomeTile>{
      for (final n in asList(s['networks'], (n) => n)) asString(n['slug']): _network(n),
    };
    final shown = tiles[s['initialNetwork']]?.listing;
    return [
      if (shown != null) _row(_s.networkOriginals(shown.title), items, shown.load),
      HomeSection(_s.networks, tiles: [...tiles.values]),
    ];
  }

  HomeTile _network(Json n) {
    final slug = asString(n['slug']);
    return HomeTile(
      Listing(asString(n['label'], slug), (p) => _repo.browse(page: p, network: slug)),
      color: _color(asStringOrNull(n['color'])));
  }

  HomeSection _category(Json s, List<MediaItem> items) {
    final slug = asString(s['initialCollection']);
    final title = _s.category(slug) ?? asString(s['title']);
    final category = _categories[slug];
    if (category == null) return HomeSection(title, items: items);
    final (genre, country, language, excluded) = category;
    return _row(title, items, (p) => _repo.browse(
      page: p, genre: genre, country: country, language: language, excludeGenre: excluded));
  }

  HomeSection _collectionTiles() => HomeSection(_s.collections, tiles: [
    for (final c in _collections)
      if (asStringOrNull(c['slug']) case final slug?)
        HomeTile(
          Listing(asString(c['title'], slug), (_) => _repo.collection(slug)),
          imageUrl: tmdbImage(asStringOrNull(c['backdropPath']), 'w500')),
  ]);

  static Color? _color(String? hex) {
    final rgb = int.tryParse(hex?.replaceFirst('#', '') ?? '', radix: 16);
    return rgb == null ? null : Color(0xFF000000 | rgb);
  }
}
