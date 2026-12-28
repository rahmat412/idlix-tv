import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/repository/idlix_repository.dart';
import '../core/store/auth_session_store.dart';
import '../l10n/strings.dart';
import 'site_home.dart';

typedef PageLoader = Future<MediaPage> Function({int page, String? sort, String? genre});
typedef TitlesLoader = Future<List<MediaItem>> Function();

/// One horizontal row on a home screen, or the place of the website's rows.
class FeedRow {
  const FeedRow(this.title, this.series, {this.sort, this.genre})
    : load = null, site = null, ranked = false, personal = false;

  const FeedRow.of(this.title, this.load, {this.ranked = false, this.personal = false})
    : series = false, sort = null, genre = null, site = null;

  const FeedRow.site(this.title, this.site)
    : series = false, sort = null, genre = null, load = null, ranked = false, personal = false;

  /// For the website's rows, what to show while they load.
  final String title;
  final bool series;
  final String? sort, genre;

  /// Takes the place of the catalog.
  final TitlesLoader? load;

  /// Picks from the website's rows, however many there are.
  final List<HomeSection> Function(SiteHome)? site;

  /// Shows each title's place in the row.
  final bool ranked;

  /// Differs per account; guests don't have it.
  final bool personal;
}

/// Loads the home rows. A row that fails is left out; only an entirely empty
/// result counts as an error.
class HomeFeed extends ChangeNotifier {
  HomeFeed(this.rows, {PageLoader? movies, PageLoader? series, this.site})
    : _movies = movies ?? IdlixRepository.instance.movies,
      _series = series ?? IdlixRepository.instance.series {
    AuthSessionStore.instance.addListener(_followAccount);
  }

  final List<FeedRow> rows;
  final PageLoader _movies, _series;
  final Future<SiteHome> Function()? site;

  bool loading = false;
  String? error;
  Map<FeedRow, List<MediaItem>> _items = const {};
  SiteHome _site = const SiteHome();
  String? _account = AuthSessionStore.instance.value?.id;
  bool _disposed = false;

  List<HomeSection> get content => [
    for (final r in rows)
      if (r.site case final pick?)
        ...pick(_site)
      else if (_items[r] case final items? when items.isNotEmpty)
        HomeSection(r.title, items: items, ranked: r.ranked,
          more: r.load != null ? null : Listing(r.title, (page) => _page(r, page))),
  ];

  /// What to show placeholders for while loading.
  Iterable<FeedRow> get expected =>
      rows.where((r) => r.title.isNotEmpty && (!r.personal || _account != null));

  bool get isEmpty => content.isEmpty;

  /// Titles for the large banner, best first.
  List<MediaItem> get banner {
    if (_site.featured.isNotEmpty) return _site.featured;
    final films = rows.where((r) => !r.series).map((r) => _items[r] ?? const <MediaItem>[]);
    final any = [...films, ...content.map((s) => s.items)];
    return any.where((l) => l.isNotEmpty).firstOrNull?.take(5).toList() ?? const [];
  }

  Future<MediaPage> _page(FeedRow r, int page) =>
      (r.series ? _series : _movies)(page: page, sort: r.sort, genre: r.genre);

  /// Null when the account changed meanwhile.
  Future<List<MediaItem>?> _load(FeedRow r) async {
    final account = _account;
    if (r.site != null || r.personal && account == null) return const [];
    var items = const <MediaItem>[];
    try {
      items = await r.load?.call() ?? (await _page(r, 1)).items;
    } catch (e) {
      debugPrint('Row "${r.title}" failed: $e');
    }
    return r.personal && account != _account ? null : items;
  }

  Future<SiteHome?> _loadSite() async {
    try {
      return await site?.call();
    } catch (e) {
      debugPrint('Website rows failed: $e');
      return null;
    }
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    error = null;
    notifyListeners();
    var (loaded, home) = await (Future.wait(rows.map(_load)), _loadSite()).wait;
    bool nothing() => home == null && loaded.every((l) => l == null || l.isEmpty);
    if (nothing()) {
      await Future<void>.delayed(const Duration(seconds: 1));
      (loaded, home) = await (Future.wait(rows.map(_load)), _loadSite()).wait;
    }
    if (_disposed) return;
    loading = false;
    if (nothing()) {
      // Keep showing what was there; a failed refresh shouldn't empty the page.
      error = S.current.failedLoadRecommendations;
    } else {
      _items = {
        for (final (i, r) in rows.indexed) r: loaded[i] ?? _items[r] ?? const [],
      };
      if (home != null) _site = home;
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
