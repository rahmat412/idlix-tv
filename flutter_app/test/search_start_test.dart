import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/core/store/recent_searches.dart';
import 'package:idlix/features/search_start.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetStores);

  test('recent searches are kept once, newest first, and survive a restart', () {
    final recent = RecentSearches.instance;
    for (var i = 0; i < 12; i++) {
      recent.add('term $i');
    }
    recent..add(' TERM 5 ')..add('x')..add('');
    expect(recent.value.length, RecentSearches.limit);
    expect(recent.value.take(3), ['TERM 5', 'term 11', 'term 10']);
    recent.remove('term 11');
    final saved = Prefs.instance.getStringList('recent_searches');
    recent.load();
    expect(recent.value, saved);
    expect(recent.value.take(2), ['TERM 5', 'term 10']);
  });

  test('top searches are loaded once an hour and stay when that fails', () async {
    var now = DateTime(2026);
    final site = SearchRepository()..failing = true;
    final start = SearchStart(repository: site, now: () => now);
    await start.loadTop();
    expect(start.top, isEmpty);
    site.failing = false;
    await start.loadTop();
    await start.loadTop();
    expect((start.top.first, site.topLoads), ('harry potter', 2));
    now = now.add(const Duration(hours: 1));
    site.failing = true;
    await start.loadTop();
    expect((start.top.length, site.topLoads), (3, 3));
    start.dispose();
  });

  test('countries are sorted by name, also those without a translation', () async {
    final start = SearchStart(repository: SearchRepository());
    final countries = await start.choices(TitleFilter.country);
    expect([for (final c in countries) c.label], ['Atlantis', 'South Korea', 'United Kingdom']);
    start.dispose();
  });

  test('filters add up, and a removed one no longer counts', () async {
    final site = SearchRepository();
    final start = SearchStart(repository: site);
    final year = (await start.choices(TitleFilter.year)).first;
    final network = (await start.choices(TitleFilter.network)).first;
    start..choose(TitleFilter.year, year)..choose(TitleFilter.network, network);
    start..choose(TitleFilter.network, network)..choose(TitleFilter.year, null);
    start.choose(TitleFilter.network, null);
    expect(site.browsed, [
      'popular 2026 null null', 'popular 2026 null netflix', 'popular null null netflix',
    ]);
    expect(start.chosen, isEmpty);
    await pumpEventQueue();
    start.dispose();
  });
}
