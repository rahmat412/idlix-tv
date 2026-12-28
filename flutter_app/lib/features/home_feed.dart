import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/repository/idlix_repository.dart';
import '../l10n/strings.dart';

typedef PageLoader = Future<MediaPage> Function({int page, String? sort, String? genre});

/// One horizontal row on a home screen.
class FeedRow {
  const FeedRow(this.title, this.series, {this.sort, this.genre});
  final String title;
  final bool series;
  final String? sort, genre;
}

/// Loads the home rows. A row that fails is left out; only an entirely empty
/// result counts as an error.
class HomeFeed extends ChangeNotifier {
  HomeFeed(this.rows, {PageLoader? movies, PageLoader? series})
    : _movies = movies ?? IdlixRepository.instance.movies,
      _series = series ?? IdlixRepository.instance.series;

  final List<FeedRow> rows;
  final PageLoader _movies, _series;

  bool loading = false;
  String? error;
  List<(FeedRow, List<MediaItem>)> content = const [];
  bool _disposed = false;

  bool get isEmpty => content.isEmpty;

  Future<List<MediaItem>> _load(FeedRow r) async {
    try {
      final load = r.series ? _series : _movies;
      return (await load(page: 1, sort: r.sort, genre: r.genre)).items;
    } catch (e) {
      debugPrint('Row "${r.title}" failed: $e');
      return const [];
    }
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    error = null;
    notifyListeners();
    var loaded = await Future.wait(rows.map(_load));
    if (loaded.every((l) => l.isEmpty)) {
      await Future<void>.delayed(const Duration(seconds: 1));
      loaded = await Future.wait(rows.map(_load));
    }
    if (_disposed) return;
    loading = false;
    final filled = [
      for (final (i, r) in rows.indexed)
        if (loaded[i].isNotEmpty) (r, loaded[i]),
    ];
    if (filled.isEmpty) {
      // Keep showing what was there; a failed refresh shouldn't empty the page.
      error = S.current.failedLoadRecommendations;
    } else {
      content = filled;
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
