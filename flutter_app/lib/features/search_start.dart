import 'package:flutter/foundation.dart';

import '../core/models/catalog.dart';
import '../core/repository/idlix_repository.dart';
import '../l10n/strings.dart';
import 'catalog_feed.dart';
import 'site_home.dart';

enum TitleFilter {
  year, country, network;

  String get label => switch (this) {
    year => S.current.year,
    country => S.current.countryFilter,
    network => S.current.network,
  };
}

/// What the search page offers before anything is typed: the website's top
/// searches, and filters over all its titles. Its text search can't be filtered.
class SearchStart extends ChangeNotifier {
  SearchStart({IdlixRepository? repository, this.now = DateTime.now})
    : _repo = repository ?? IdlixRepository.instance;

  final IdlixRepository _repo;
  final DateTime Function() now;
  static const _maxAge = Duration(hours: 1);

  List<String> top = const [];
  final chosen = <TitleFilter, FilterChoice>{};

  /// Everything that matches [chosen].
  late final titles = CatalogFeed.of(Listing('', (page) => _repo.browse(
    page: page, sort: 'popular',
    year: chosen[TitleFilter.year]?.value,
    country: chosen[TitleFilter.country]?.value,
    network: chosen[TitleFilter.network]?.value)));

  final _choices = <TitleFilter, List<FilterChoice>>{};
  DateTime? _loadedAt;
  bool _disposed = false;

  /// Keeps the old top searches when the website can't be reached.
  Future<void> loadTop() async {
    final loadedAt = _loadedAt;
    if (loadedAt != null && now().difference(loadedAt) < _maxAge) return;
    try {
      final found = await _repo.topSearches();
      if (_disposed) return;
      top = found;
      _loadedAt = now();
      notifyListeners();
    } catch (_) {}
  }

  Future<List<FilterChoice>> choices(TitleFilter filter) async {
    final found = _choices[filter] ?? await switch (filter) {
      TitleFilter.year => _repo.years(),
      TitleFilter.country => _repo.countries(),
      TitleFilter.network => _repo.networks(),
    };
    if (found.isNotEmpty) _choices[filter] = found;
    if (filter != TitleFilter.country) return found;
    return [
      for (final c in found) FilterChoice(c.value, S.current.country(c.value, orElse: c.label)),
    ]..sort((a, b) => a.label.compareTo(b.label));
  }

  void choose(TitleFilter filter, FilterChoice? choice) {
    if (chosen[filter]?.value == choice?.value) return;
    choice == null ? chosen.remove(filter) : chosen[filter] = choice;
    _filtersChanged();
  }

  void reset() {
    chosen.clear();
    _filtersChanged();
  }

  void _filtersChanged() {
    if (chosen.isNotEmpty) titles.restart();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    titles.dispose();
    super.dispose();
  }
}
