import 'package:flutter/foundation.dart';

import 'prefs.dart';

/// What was searched for on this device, newest first.
class RecentSearches extends ValueNotifier<List<String>> {
  RecentSearches._() : super(const []);
  static final instance = RecentSearches._();

  static const _key = 'recent_searches';
  static const limit = 10;

  void load() => value = Prefs.instance.getStringList(_key) ?? const [];

  void add(String term) {
    final t = term.trim();
    if (t.length < 2) return;
    _save([t, ..._without(t)].take(limit).toList());
  }

  void remove(String term) => _save(_without(term));

  void clear() => _save(const []);

  List<String> _without(String term) =>
      [for (final v in value) if (v.toLowerCase() != term.toLowerCase()) v];

  void _save(List<String> terms) {
    value = terms;
    Prefs.instance.setStringList(_key, terms);
  }
}
