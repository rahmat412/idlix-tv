import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/repository/idlix_repository.dart';
import '../core/store/auth_session_store.dart';
import '../l10n/strings.dart';

typedef PageLoader = Future<MediaPage> Function({int page, String? sort, String? genre});
typedef TitlesLoader = Future<List<MediaItem>> Function();

/// One horizontal row on a home screen.
class FeedRow {
  const FeedRow(this.title, this.series, {this.sort, this.genre})
    : load = null, ranked = false, personal = false;

  const FeedRow.of(this.title, this.load, {this.ranked = false, this.personal = false})
    : series = false, sort = null, genre = null;

  final String title;
  final bool series;
  final String? sort, genre;

  /// Takes the place of the catalog.
  final TitlesLoader? load;

  /// Shows each title's place in the row.
  final bool ranked;

  /// Differs per account; guests don't have it.
  final bool personal;
}

/// Loads the home rows. A row that fails is left out; only an entirely empty
/// result counts as an error.
class HomeFeed extends ChangeNotifier {
  HomeFeed(this.rows, {PageLoader? movies, PageLoader? series, this.featured})
    : _movies = movies ?? IdlixRepository.instance.movies,
      _series = series ?? IdlixRepository.instance.series {
    AuthSessionStore.instance.addListener(_followAccount);
  }

  final List<FeedRow> rows;
  final PageLoader _movies, _series;
  final TitlesLoader? featured;

  bool loading = false;
  String? error;
  Map<FeedRow, List<MediaItem>> _items = const {};
  List<MediaItem> _featured = const [];
  String? _account = AuthSessionStore.instance.value?.id;
  bool _disposed = false;

  List<(FeedRow, List<MediaItem>)> get content => [
    for (final r in rows)
      if (_items[r] case final items? when items.isNotEmpty) (r, items),
  ];

  /// What to show placeholders for while loading.
  Iterable<FeedRow> get expected => rows.where((r) => !r.personal || _account != null);

  bool get isEmpty => _items.values.every((l) => l.isEmpty);

  /// Titles for the large banner, best first.
  List<MediaItem> get banner => _featured.isNotEmpty
      ? _featured
      : content.where((r) => !r.$1.series).firstOrNull?.$2.take(5).toList() ??
            content.firstOrNull?.$2.take(5).toList() ??
            const [];

  /// Null when the account changed meanwhile.
  Future<List<MediaItem>?> _load(FeedRow r) async {
    final account = _account;
    if (r.personal && account == null) return const [];
    var items = const <MediaItem>[];
    try {
      final custom = r.load;
      items = custom != null
          ? await custom()
          : (await (r.series ? _series : _movies)(page: 1, sort: r.sort, genre: r.genre)).items;
    } catch (e) {
      debugPrint('Row "${r.title}" failed: $e');
    }
    return r.personal && account != _account ? null : items;
  }

  Future<List<MediaItem>> _loadFeatured() async {
    try {
      return await featured?.call() ?? const [];
    } catch (e) {
      debugPrint('Banner failed: $e');
      return const [];
    }
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    error = null;
    notifyListeners();
    final banner = _loadFeatured();
    var loaded = await Future.wait(rows.map(_load));
    if (loaded.every((l) => l == null || l.isEmpty)) {
      await Future<void>.delayed(const Duration(seconds: 1));
      loaded = await Future.wait(rows.map(_load));
    }
    final featured = await banner;
    if (_disposed) return;
    loading = false;
    if (loaded.every((l) => l == null || l.isEmpty)) {
      // Keep showing what was there; a failed refresh shouldn't empty the page.
      error = S.current.failedLoadRecommendations;
    } else {
      _items = {
        for (final (i, r) in rows.indexed) r: loaded[i] ?? _items[r] ?? const [],
      };
      if (featured.isNotEmpty) _featured = featured;
    }
    notifyListeners();
  }

  Future<void> _followAccount() async {
    final id = AuthSessionStore.instance.value?.id;
    if (id == _account) return;
    _account = id;
    for (final r in rows.where((r) => r.personal)) {
      _items = {..._items, r: const []};
      notifyListeners();
      final items = await _load(r);
      if (items == null) return;
      _items = {..._items, r: items};
      notifyListeners();
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    AuthSessionStore.instance.removeListener(_followAccount);
    super.dispose();
  }
}
