import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/repository/idlix_repository.dart';
import '../l10n/strings.dart';
import 'home_feed.dart';
import 'site_home.dart';

/// `(slug, label)`; the backend's genre names are English in both apps.
const catalogGenres = [
  ('action', 'Action'), ('adventure', 'Adventure'), ('animation', 'Animation'),
  ('comedy', 'Comedy'), ('crime', 'Crime'), ('drama', 'Drama'),
  ('horror', 'Horror'), ('science-fiction', 'Sci-Fi'), ('thriller', 'Thriller'),
];

/// An endless, genre-filtered grid.
class CatalogFeed extends ChangeNotifier {
  CatalogFeed({required bool series, PageLoader? loader})
    : _load = loader ??
          (series ? IdlixRepository.instance.series : IdlixRepository.instance.movies);

  CatalogFeed.of(Listing listing)
    : _load = (({int page = 1, String? sort, String? genre}) => listing.load(page));

  final PageLoader _load;
  List<MediaItem> items = const [];
  String? genre;
  bool loading = false;
  bool loadingMore = false;
  bool hasMore = true;
  String? error;
  int _page = 0;
  int _generation = 0;
  bool _disposed = false;

  void selectGenre(String? value) {
    if (value == genre) return;
    genre = value;
    items = const [];
    refresh();
  }

  Future<void> refresh() => _fetch(1);

  Future<void> loadMore() async {
    if (loading || loadingMore || !hasMore) return;
    await _fetch(_page + 1);
  }

  Future<void> _fetch(int page) async {
    final generation = ++_generation;
    page == 1 ? loading = true : loadingMore = true;
    error = null;
    _notify();
    try {
      final r = await _load(page: page, genre: genre);
      if (generation != _generation) return;
      final known = page == 1 ? <String>{} : {for (final i in items) i.id};
      items = [
        if (page > 1) ...items,
        // Pages shift while browsing; the same title can come back.
        for (final i in r.items)
          if (known.add(i.id)) i,
      ];
      _page = page;
      hasMore = r.items.isNotEmpty && page < r.totalPages;
    } catch (_) {
      if (generation != _generation) return;
      error = S.current.unableToConnect;
      // Stops the grid from retrying on every scroll; refresh starts over.
      hasMore = false;
    }
    loading = loadingMore = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Search-as-you-type.
class SearchFeed extends ChangeNotifier {
  SearchFeed({Future<List<MediaItem>> Function(String)? search})
    : _search = search ?? IdlixRepository.instance.search;

  final Future<List<MediaItem>> Function(String) _search;
  static const debounce = Duration(milliseconds: 400);
  static const popular = [
    'Avengers', 'Batman', 'Spider-Man', 'Anime', 'Action', 'Horror', 'Drama', 'Comedy',
  ];

  String query = '';
  List<MediaItem> results = const [];
  bool searching = false;
  String? error;
  Timer? _timer;
  int _generation = 0;

  void setQuery(String value) {
    if (value == query) return;
    final sameTerm = value.trim() == query.trim();
    query = value;
    if (sameTerm) return notifyListeners();
    _timer?.cancel();
    final generation = ++_generation;
    error = null;
    if (value.trim().length < 2) {
      searching = false;
      results = const [];
    } else {
      searching = true;
      _timer = Timer(debounce, () => _run(generation, value.trim()));
    }
    notifyListeners();
  }

  Future<void> _run(int generation, String term) async {
    List<MediaItem> found = const [];
    String? failure;
    try {
      found = await _search(term);
    } catch (_) {
      failure = S.current.unableToConnect;
    }
    if (generation != _generation) return;
    results = found;
    error = failure;
    searching = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _generation = -1;
    super.dispose();
  }
}
