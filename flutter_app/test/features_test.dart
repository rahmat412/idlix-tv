import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/features/catalog_feed.dart';
import 'package:idlix/features/home_feed.dart';
import 'package:idlix/features/site_home.dart';
import 'package:idlix/tv/scrub.dart';

import 'support.dart';

void main() {
  setUp(resetStores);

  test('home feed leaves out rows that fail', () async {
    final f = HomeFeed(
      const [FeedRow('A', false), FeedRow('B', true)],
      movies: ({int page = 1, String? sort, String? genre}) async =>
          MediaPage(items: titles('m', 2)),
      series: ({int page = 1, String? sort, String? genre}) async => throw StateError('x'));
    await f.load();
    expect(f.content.map((r) => r.title), ['A']);
    expect(f.error, isNull);
  });

  test('banner shows featured titles, else the first films', () async {
    var featured = titles('star', 3);
    final f = HomeFeed(
      const [FeedRow('Series', true), FeedRow('Films', false)],
      movies: ({int page = 1, String? sort, String? genre}) async =>
          MediaPage(items: titles('m', 9)),
      series: ({int page = 1, String? sort, String? genre}) async =>
          MediaPage(items: titles('s', 9)),
      site: () async => featured.isEmpty ? throw StateError('x') : SiteHome(featured: featured));
    addTearDown(f.dispose);
    featured = [];
    await f.load();
    expect(f.banner.map((m) => m.id), ['m1', 'm2', 'm3', 'm4', 'm5']);
    featured = titles('star', 3);
    await f.load();
    expect(f.banner, featured);
  });

  test('a personal row belongs to one account', () async {
    final account = AuthSessionStore.instance..setGuest();
    addTearDown(account.setGuest);
    final answers = <String, Completer<List<MediaItem>>>{};
    final f = HomeFeed(
      [
        const FeedRow('Films', false),
        FeedRow.of('Yours', () => (answers[account.value!.id] = Completer()).future, personal: true),
      ],
      movies: ({int page = 1, String? sort, String? genre}) async =>
          MediaPage(items: titles('m', 2)));
    addTearDown(f.dispose);
    Iterable<String> rows() => f.content.map((r) => '${r.title} ${r.items.first.id}');
    await f.load();
    expect(rows(), ['Films m1']);
    account.setAuthenticated(const IdlixUser(id: 'a'));
    account.setAuthenticated(const IdlixUser(id: 'b'));
    answers['b']!.complete(titles('b', 1));
    answers['a']!.complete(titles('a', 1));
    await pumpEventQueue();
    expect(rows(), ['Films m1', 'Yours b1']);
    account.setGuest();
    expect(rows(), ['Films m1']);
  });

  test('full-size images of TMDB are asked for smaller', () {
    const item = MediaItem(
      posterPath: 'https://image.tmdb.org/t/p/original/p.jpg', logoPath: '/l.png');
    expect(item.posterUrl, 'https://image.tmdb.org/t/p/w342/p.jpg');
    expect(item.logoUrl, 'https://image.tmdb.org/t/p/w500/l.png');
  });

  test('catalog: pages append without repeats, genre restarts, end is detected', () async {
    final asked = <(int, String?)>[];
    final f = CatalogFeed(series: false, loader: ({int page = 1, String? sort, String? genre}) async {
      asked.add((page, genre));
      final all = titles('m', 5);
      return MediaPage(
        items: page == 1 ? all.take(3).toList() : all.skip(2).toList(),
        page: page, totalPages: 2);
    });
    await f.refresh();
    await f.loadMore();
    expect(f.items.map((i) => i.id), ['m1', 'm2', 'm3', 'm4', 'm5']);
    expect(f.hasMore, isFalse);
    await f.loadMore();
    expect(asked, [(1, null), (2, null)]);
    f.selectGenre('action');
    await pumpEventQueue();
    expect(asked.last, (1, 'action'));
    expect(f.items.length, 3);
  });

  testWidgets('search waits for typing to stop and ignores stale answers', (t) async {
    final pending = <String, Completer<List<MediaItem>>>{};
    final f = SearchFeed(search: (q) => (pending[q] = Completer()).future);
    f.setQuery('ba');
    await t.pump(const Duration(milliseconds: 100));
    f.setQuery('bat');
    await t.pump(SearchFeed.debounce);
    expect(pending.keys, ['bat']);
    f.setQuery('batman');
    await t.pump(SearchFeed.debounce);
    pending['batman']!.complete(titles('new', 1));
    pending['bat']!.complete(titles('old', 1));
    await t.pump();
    expect(f.results.single.id, 'new1');
    f.dispose();
  });

  test('scrub steps grow with the streak and restart after a pause or a turn', () {
    final a = ScrubAccelerator();
    var now = 0;
    int press([int dir = 1, int gap = 100, int duration = 7200000]) =>
        a.step(direction: dir, durationMs: duration, nowMs: now += gap) ~/ 1000;
    final steps = [for (var i = 0; i < 15; i++) press()];
    expect((steps[0], steps[2], steps[7], steps[14]), (30, 60, 120, 300));
    expect(press(1, 1000), 30);
    expect(press(-1), -30);
    expect(press(1, 1000, 600000), 10);
  });
}
