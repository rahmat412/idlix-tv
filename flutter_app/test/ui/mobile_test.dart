import 'dart:async';

import 'package:filter_player/filter_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/repository/watch_history_sync.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/recent_searches.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/features/catalog_feed.dart';
import 'package:idlix/features/home_feed.dart';
import 'package:idlix/features/search_start.dart';
import 'package:idlix/features/site_home.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/account_page.dart';
import 'package:idlix/mobile/catalog_page.dart';
import 'package:idlix/mobile/comments_sheet.dart';
import 'package:idlix/mobile/detail_controller.dart';
import 'package:idlix/mobile/detail_page.dart';
import 'package:idlix/mobile/filter_sheet.dart';
import 'package:idlix/mobile/hero_pager.dart';
import 'package:idlix/mobile/home_page.dart';
import 'package:idlix/mobile/library_page.dart';
import 'package:idlix/mobile/listing_page.dart';
import 'package:idlix/mobile/media_widgets.dart';
import 'package:idlix/mobile/search_page.dart';
import 'package:idlix/mobile/settings_page.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:idlix/ui/ranked.dart';
import 'package:idlix/ui/tile_art.dart';
import 'package:idlix/ui/watched_mark.dart';

import '../fake_my_list_api.dart';
import '../fake_progress_api.dart';
import '../support.dart';
import 'fake_video.dart';

Future<void> _pump(WidgetTester t, Widget child, {
  double textScale = 1, Size size = const Size(360, 740),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    builder: (c, w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
    home: child is Scaffold ? child : Scaffold(body: child)));
  await t.pump(const Duration(milliseconds: 300));
}

HomeFeed _feed({bool fail = false}) => HomeFeed(
  const [FeedRow('Trending', false), FeedRow('Series', true)],
  movies: ({int page = 1, String? sort, String? genre}) async =>
      fail ? throw StateError('offline') : MediaPage(items: titles('m', 8)),
  series: ({int page = 1, String? sort, String? genre}) async =>
      fail ? throw StateError('offline') : MediaPage(items: titles('s', 8, type: 'tv_series')));

SearchPage _search(SearchRepository site) => SearchPage(
  feed: SearchFeed(search: (q) async => titles(q, 4)), start: SearchStart(repository: site));

void main() {
  setUp(resetStores);

  for (final scale in [1.0, 1.6]) {
    testWidgets('home shows hero, continue watching and rows (text x$scale)', (t) async {
      WatchHistoryStore.instance.recordStart(
        contentId: 'h', contentType: 'movie', title: 'Halfway');
      WatchHistoryStore.instance.updateProgress('h', 1200000, 6000000);
      await _pump(t, HomePage(onOpenDownloads: () {}, feed: _feed()), textScale: scale);
      expect(find.byType(HeroPager), findsOneWidget);
      expect(find.text('Halfway'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -500));
      await t.pump();
      expect(find.text('Trending'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('home offline offers retry and downloads', (t) async {
    var opened = 0;
    await _pump(t, HomePage(onOpenDownloads: () => opened++, feed: _feed(fail: true)));
    await t.pump(const Duration(seconds: 2));
    await t.tap(find.byIcon(Icons.download));
    expect(opened, 1);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });

  for (final (size, scale) in [
    (const Size(360, 740), 1.0), (const Size(320, 568), 1.6),
    (const Size(740, 360), 1.0), (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('home banner and top 10 fit $size (text x$scale)', (t) async {
      final api = FakeMyListApi();
      useMyList(api);
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final feed = HomeFeed(
        [FeedRow.of('Top', () async => titles('Best', 10), ranked: true)],
        site: () async => SiteHome(featured: [
          for (final m in titles('Star', 2))
            MediaItem(
              id: m.id, title: m.title, slug: m.slug, overview: 'Long story. ' * 60,
              genres: const [Genre(name: 'Science Fiction'), Genre(name: 'Adventure')]),
        ]));
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: Scaffold(body: HomePage(onOpenDownloads: () {}, feed: feed))));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Star 1'), findsOneWidget);
      await t.tap(find.byIcon(Icons.add).first);
      await t.pump();
      expect(api.sent, ['+Star1']);
      expect(find.byIcon(Icons.check), findsOneWidget);
      if (size.width >= 700) {
        await t.tap(find.byIcon(Icons.chevron_right));
        await t.pumpAndSettle();
        expect(find.text('Star 2'), findsOneWidget);
        expect(find.byIcon(Icons.chevron_right), findsNothing);
      }
      final page = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      page.jumpTo(size.height);
      await t.pump();
      page.jumpTo(page.maxScrollExtent);
      await t.pump();
      expect(find.text('1'), findsWidgets);
      await t.drag(find.byType(Ranked).first, const Offset(-3000, 0));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('10'), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }

  for (final (size, scale) in [
    (const Size(360, 740), 1.0), (const Size(320, 568), 1.6), (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('home rows stay in place once loaded at $size (text x$scale)', (t) async {
      final gate = Completer<void>();
      final feed = HomeFeed([
        FeedRow.of('Top', () => gate.future.then((_) => titles('Best', 10)), ranked: true),
        FeedRow.of('For you', () async => titles('Mine', 3), personal: true),
        const FeedRow('Trending', false),
      ], movies: ({int page = 1, String? sort, String? genre}) =>
          gate.future.then((_) => MediaPage(items: titles('m', 8))));
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: Scaffold(body: HomePage(onOpenDownloads: () {}, feed: feed))));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(HeroPlaceholder), findsOneWidget);
      expect(find.byType(Spinner), findsNothing);
      expect(find.text('For you', skipOffstage: false), findsNothing);
      double top() => t.getTopLeft(find.text('Top', skipOffstage: false)).dy;
      final before = top();
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byType(HeroPlaceholder), findsNothing);
      expect(find.byType(HeroPager), findsOneWidget);
      expect(top(), before);
      expect(t.takeException(), isNull);
    });
  }

  for (final failing in [false, true]) {
    testWidgets('home removes one title${failing ? ', or says it could not' : ''}', (t) async {
      final api = FakeProgressApi()..titles = [serverTitle('Seen', 300)];
      final sync = WatchHistorySync.instance = WatchHistorySync(api: api)..start();
      AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u'));
      addTearDown(() {
        AuthSessionStore.instance.setGuest();
        sync.dispose();
        WatchHistorySync.instance = WatchHistorySync();
      });
      await _pump(t, HomePage(onOpenDownloads: () {}, feed: _feed()), textScale: 1.6);
      api.failing = failing;
      await t.scrollUntilVisible(find.byIcon(Icons.more_vert), 100,
        scrollable: find.byType(Scrollable).first);
      await t.tap(find.byIcon(Icons.more_vert));
      await t.pumpAndSettle();
      expect(find.text(S.current.removeAccountTitleMessage), findsOneWidget);
      expect(api.removed, isEmpty);
      await t.tap(find.text(S.current.removeTitle));
      await t.pumpAndSettle();
      expect(api.removed, failing ? isEmpty : ['movie/Seen']);
      expect(find.text('Seen'), failing ? findsOneWidget : findsNothing);
      expect(find.text(S.current.historyNotChanged), failing ? findsOneWidget : findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a guest removes a title by holding it, and can change their mind', (t) async {
    WatchHistoryStore.instance.recordStart(contentId: 'h', contentType: 'movie', title: 'Halfway');
    WatchHistoryStore.instance.updateProgress('h', 1200000, 6000000);
    await _pump(t, LibraryPage(tab: ValueNotifier(LibraryTab.history)));
    await t.longPress(find.text('Halfway'));
    await t.pumpAndSettle();
    expect(find.text(S.current.removeTitleMessage), findsOneWidget);
    await t.tapAt(const Offset(180, 40));
    await t.pumpAndSettle();
    expect(find.text('Halfway'), findsOneWidget);
    await t.longPress(find.text('Halfway'));
    await t.pumpAndSettle();
    await t.tap(find.text(S.current.removeTitle));
    await t.pumpAndSettle();
    expect(find.text('Halfway'), findsNothing);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('home opens the list behind a row and a tile (text x$scale)', (t) async {
      final asked = <String>[];
      Listing list(String name) => Listing(name, (page) async {
        asked.add('$name $page');
        return MediaPage(items: titles('$name$page-', 20), page: page, totalPages: 3);
      });
      await _pump(t, HomePage(onOpenDownloads: () {}, feed: HomeFeed(
        [FeedRow.site('', (h) => h.above)],
        site: () async => SiteHome(above: [
          HomeSection('Networks', tiles: [HomeTile(list('HBO'), color: AppColors.red)]),
          HomeSection('Christmas', items: titles('x', 4), more: list('Christmas')),
        ]))), textScale: scale);
      final page = find.byType(Scrollable).first;
      for (final (tap, name) in [
        (find.byType(TileArt), 'HBO'), (find.text(S.current.seeAll), 'Christmas'),
      ]) {
        await t.scrollUntilVisible(tap, 200, scrollable: page);
        await t.tap(tap);
        await t.pumpAndSettle();
        expect(find.text('${name}1- 1'), findsOneWidget);
        final grid = find.byType(PosterGrid);
        await t.drag(grid, const Offset(0, -3000));
        await t.pumpAndSettle();
        expect(asked, contains('$name 2'));
        await t.pageBack();
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('home shows My List and Favourites even offline', (t) async {
    useMyList(FakeMyListApi()..titles = titles('Saved', 2),
      favourites: FakeMyListApi()..titles = titles('Loved', 2));
    await _pump(t, HomePage(onOpenDownloads: () {}, feed: _feed(fail: true)));
    await t.pump(const Duration(seconds: 2));
    expect(find.text(S.current.myList), findsOneWidget);
    expect(find.text('Saved 1'), findsOneWidget);
    expect(t.getTopLeft(find.text(S.current.favourites)).dy,
      greaterThan(t.getTopLeft(find.text(S.current.myList)).dy));
    expect(find.text('Loved 1'), findsOneWidget);
    await t.scrollUntilVisible(find.byIcon(Icons.refresh), 200,
      scrollable: find.byType(Scrollable).first);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('title page: details, progress and similar titles (text x$scale)', (t) async {
      final opened = catchLinks(t);
      watch(1, 1, 100);
      watch(1, 2, 50);
      const args = DetailArgs(contentType: 'series', slug: 'show');
      await _pump(t, DetailPage(args, controller:
        DetailController(args, repository: SeriesRepository())), textScale: scale);
      await t.pump();
      final s = S.current;
      expect(find.text('Trust no one.'), findsOneWidget);
      expect(find.text('${s.resume} S1E2 • ${s.remainingMinutes(20)}'), findsOneWidget);
      await t.tap(find.text(s.trailer));
      await t.pump();
      expect(opened, ['https://www.youtube.com/watch?v=abc']);
      expect(find.text(s.trailerNotOpened), findsNothing);
      await t.tap(find.text(s.trailer));
      await t.pumpAndSettle();
      expect(find.text(s.trailerNotOpened), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.text(s.trailerNotOpened), findsNothing);

      final page = find.byType(Scrollable).first;
      Future<void> opens(String label, String first) async {
        await t.scrollUntilVisible(find.text(label), 100, scrollable: page);
        await t.ensureVisible(find.text(label));
        await t.pumpAndSettle();
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(find.widgetWithText(AppBar, label), findsOneWidget);
        expect(find.text(first), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
      }
      Future<void> staysHere(String label) async {
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(find.byType(ListingPage), findsNothing);
      }
      await opens('Drama', 'Genre drama 1');
      await staysHere('Old');
      await opens('Ana', 'By 7 1');
      await staysHere('Ben');
      await t.scrollUntilVisible(find.textContaining('2. Part 2'), 100, scrollable: page);
      expect(find.bySemanticsLabel(RegExp('Part 1.*${s.watched}|${s.watched}.*Part 1', dotAll: true)),
        findsOneWidget);
      expect(t.widget<LinearProgressIndicator>(
        find.descendant(of: find.byType(WatchedMark), matching: find.byType(LinearProgressIndicator)),
      ).value, 0.5);
      await opens('Cleo', 'With 9 1');
      await t.scrollUntilVisible(find.text('Like 1'), 100, scrollable: page);
      expect(find.text(s.moreLikeThis), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final (size, scale) in [
    (const Size(360, 740), 1.0), (const Size(360, 740), 1.6), (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('title page: standing, order and comments at $size (text x$scale)', (t) async {
      const args = DetailArgs(contentType: 'series', slug: 'show');
      final c = DetailController(args, repository: SeriesRepository());
      await _pump(t, DetailPage(args, controller: c), textScale: scale, size: size);
      await t.pump();
      await t.pump();
      final s = S.current;
      for (final fact in ['2026', s.seasonCount(2), s.country('KR'), 'KO', s.ongoing]) {
        expect(find.text(fact), findsOneWidget, reason: fact);
      }
      expect(find.text('HD'), findsNothing);
      final page = find.byType(Scrollable).first;
      Future<void> see(Finder what) async {
        await t.scrollUntilVisible(what, 120, scrollable: page);
        await t.ensureVisible(what);
        await t.pumpAndSettle();
      }
      await see(find.text(s.rankToday(3, series: true)));
      expect(find.text('2.6K'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(s.favouriteCount(12))), findsOneWidget);
      await see(find.byTooltip(s.newestFirst));
      await t.tap(find.byTooltip(s.newestFirst));
      await t.pump();
      expect([for (final e in c.listedEpisodes) e.id], ['s1e3', 's1e2', 's1e1']);
      await see(find.textContaining('${s.date(DateTime(2026, 12, 3))} • ★ 8.0'));

      await t.scrollUntilVisible(find.byType(CommentsCard), -120, scrollable: page);
      await t.ensureVisible(find.byType(CommentsCard));
      await t.pumpAndSettle();
      expect(find.text('9.1/10'), findsOneWidget);
      await t.tap(find.byType(CommentsCard));
      await t.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet);
      if (size.width < 700) expect(t.getTopLeft(sheet).dy, closeTo(size.width * 9 / 16, 1));
      final list = find.descendant(of: sheet, matching: find.byType(Scrollable)).first;
      Finder inside(Finder what) => find.descendant(of: sheet, matching: what);
      Future<void> read(Finder what) async {
        await t.scrollUntilVisible(what, 80, scrollable: list);
        await t.pumpAndSettle();
      }
      await read(find.text(s.moreReplies(2)).first);
      await t.ensureVisible(find.text(s.moreReplies(2)).first);
      await t.pumpAndSettle();
      await t.tap(find.text(s.moreReplies(2)).first);
      await t.pumpAndSettle();
      await read(find.text('@Eve Reply 3'));
      expect(find.text('Reply 1'), findsWidgets);
      await read(find.text('About more, best'));

      await t.tap(inside(find.byIcon(Icons.sort)));
      await t.pumpAndSettle();
      await t.tap(find.text(s.sortLatest).last);
      await t.pumpAndSettle();
      expect(c.comments.comments.first.text, 'About show, latest');
      await t.tap(find.widgetWithText(ChoiceChip, 'S1E1'));
      await t.pumpAndSettle();
      expect(c.comments.comments.first.text, 'About s1e1, latest');
      await t.tap(find.widgetWithText(ChoiceChip, s.reviews));
      await t.pumpAndSettle();
      expect(inside(find.text(s.noReviews)), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('My List button saves to the account and says when it cannot', (t) async {
    final api = FakeMyListApi();
    useMyList(api);
    await _pump(t, DetailPage(
      const DetailArgs(contentType: 'movie', slug: 'film'),
      controller: DetailController(
        const DetailArgs(contentType: 'movie', slug: 'film'), repository: FilmRepository())));
    await t.tap(find.text(S.current.myList));
    await t.pump();
    expect(api.sent, ['+f']);
    expect(find.text(S.current.inMyList), findsOneWidget);
    api.failing = true;
    await t.tap(find.text(S.current.inMyList));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text(S.current.inMyList), findsOneWidget);
    expect(find.text(S.current.myListNotChanged(null)), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Favourite button has its own list and says when that is full', (t) async {
    final api = FakeMyListApi(), favourites = FakeMyListApi();
    useMyList(api, favourites: favourites);
    await _pump(t, DetailPage(
      const DetailArgs(contentType: 'movie', slug: 'film'),
      controller: DetailController(
        const DetailArgs(contentType: 'movie', slug: 'film'), repository: FilmRepository())));
    await t.tap(find.text(S.current.favourite));
    await t.pump();
    expect(favourites.sent, ['+f']);
    expect(api.sent, isEmpty);
    expect(find.bySemanticsLabel(RegExp(S.current.inFavourites)), findsOneWidget);
    await t.tap(find.text(S.current.favourite));
    await t.pump();
    expect(favourites.sent, ['+f', '-f']);
    favourites.limit = 0;
    await t.tap(find.text(S.current.favourite));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.favorite), findsNothing);
    expect(find.text(S.current.favouritesNotChanged(0)), findsOneWidget);
    expect(find.text(S.current.myList), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('catalog loads the next page near the end', (t) async {
    final pages = <int>[];
    await _pump(t, CatalogPage(series: false, feed: CatalogFeed(series: false,
      loader: ({int page = 1, String? sort, String? genre}) async {
        pages.add(page);
        return MediaPage(items: titles('p$page-', 24), page: page, totalPages: 9);
      })));
    expect(pages.first, 1);
    final before = pages.length;
    await t.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await t.pump(const Duration(milliseconds: 300));
    expect(pages.length, greaterThan(before));
    expect(t.takeException(), isNull);
  });

  testWidgets('search: a popular term fills the grid', (t) async {
    await _pump(t, _search(SearchRepository()));
    await t.tap(find.text('dune'));
    await t.pump(SearchFeed.debounce);
    await t.pump();
    expect(find.byType(PosterCard), findsNWidgets(4));
    expect(RecentSearches.instance.value, ['dune']);
  });

  testWidgets('search: recent searches can be repeated and removed', (t) async {
    for (final term in ['one', 'two', 'three']) {
      RecentSearches.instance.add(term);
    }
    await _pump(t, _search(SearchRepository()));
    await t.tap(find.byTooltip(S.current.delete).first);
    await t.pump();
    expect(RecentSearches.instance.value, ['two', 'one']);
    await t.tap(find.text('one'));
    await t.pump(SearchFeed.debounce);
    await t.pump();
    expect(find.byType(PosterCard), findsNWidgets(4));
    await t.tap(find.byIcon(Icons.close));
    await t.pump();
    expect(RecentSearches.instance.value, ['one', 'two']);
    await t.tap(find.text(S.current.clearAll));
    await t.pump();
    expect(find.text(S.current.recentSearches), findsNothing);
  });

  testWidgets('search: filters show matching titles until they are reset', (t) async {
    final site = SearchRepository();
    await _pump(t, _search(site));
    Future<void> choose(TitleFilter filter, String value) async {
      await t.tap(find.text(filter.label));
      await t.pumpAndSettle();
      await t.tap(find.text(value));
      await t.pumpAndSettle();
    }
    await choose(TitleFilter.year, '2024');
    expect(find.byType(PosterCard), findsNWidgets(3));
    site.found = 0;
    await choose(TitleFilter.country, 'South Korea');
    expect(site.browsed, ['popular 2024 null null', 'popular 2024 KR null']);
    expect(find.text(S.current.noTitlesMatch), findsOneWidget);
    await t.enterText(find.byType(TextField), 'bat');
    await t.pump(SearchFeed.debounce);
    await t.pump();
    expect(find.byType(FilterChips), findsNothing);
    await t.enterText(find.byType(TextField), '');
    await t.pumpAndSettle();
    expect(find.text('2024'), findsOneWidget);
    await t.tap(find.byTooltip(S.current.resetFilters));
    await t.pumpAndSettle();
    expect(find.text('dune'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('search: a filter that did not load can be tried again', (t) async {
    final site = SearchRepository()..failing = true;
    await _pump(t, _search(site));
    await t.tap(find.text(S.current.network));
    await t.pumpAndSettle();
    expect(find.text('HBO'), findsNothing);
    site.failing = false;
    await t.tap(find.text(S.current.retry));
    await t.pumpAndSettle();
    expect(find.text('HBO'), findsOneWidget);
  });

  testWidgets('library: clearing the account says so, and keeps all when it fails', (t) async {
    final api = FakeProgressApi()..titles = [serverTitle('Seen', 300)];
    final sync = WatchHistorySync.instance = WatchHistorySync(api: api)..start();
    AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u'));
    addTearDown(() {
      AuthSessionStore.instance.setGuest();
      sync.dispose();
      WatchHistorySync.instance = WatchHistorySync();
    });
    await _pump(t, LibraryPage(tab: ValueNotifier(LibraryTab.history)));
    expect(find.text('Seen'), findsOneWidget);
    for (final failing in [true, false]) {
      api.failing = failing;
      await t.tap(find.byIcon(Icons.delete_outline));
      await t.pumpAndSettle();
      expect(find.text(S.current.clearAccountHistoryMessage), findsOneWidget);
      await t.tap(find.byType(TextButton).last);
      await t.pumpAndSettle();
      expect(find.text(S.current.historyNotChanged), failing ? findsOneWidget : findsNothing);
      expect(find.text('Seen'), failing ? findsOneWidget : findsNothing);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
    }
    expect(api.cleared, 1);
  });

  testWidgets('library: history clears only after confirming', (t) async {
    WatchHistoryStore.instance.recordStart(contentId: 'h', contentType: 'movie', title: 'Seen');
    final tab = ValueNotifier(LibraryTab.history);
    await _pump(t, LibraryPage(tab: tab));
    expect(find.text('Seen'), findsOneWidget);
    await t.tap(find.byIcon(Icons.delete_outline));
    await t.pumpAndSettle();
    expect(WatchHistoryStore.instance.value, isNotEmpty);
    await t.tap(find.byType(TextButton).last);
    await t.pumpAndSettle();
    expect(WatchHistoryStore.instance.value, isEmpty);
    tab.value = LibraryTab.downloads;
    await t.pump();
    expect(t.takeException(), isNull);
  });

  for (final (name, page) in [
    ('settings', const SettingsPage()), ('account', const AccountPage()),
  ]) {
    testWidgets('$name scrolls to the end without overflow at large text', (t) async {
      FilterPlayer.instance = FakeFilterPlayer(isDefault: true);
      addTearDown(() => FilterPlayer.instance = null);
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.6)), child: w!),
        home: page));
      for (var i = 0; i < 12; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -500));
        await t.pump();
      }
      final e = t.takeException();
      expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : null);
    });
  }
}
