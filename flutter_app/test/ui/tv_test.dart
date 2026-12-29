import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/comment.dart';
import 'package:idlix/core/models/player_appearance.dart';
import 'package:idlix/core/repository/my_list.dart';
import 'package:idlix/core/store/player_appearance_store.dart';
import 'package:idlix/core/store/recent_searches.dart';
import 'package:idlix/features/catalog_feed.dart';
import 'package:idlix/features/home_feed.dart';
import 'package:idlix/features/search_start.dart';
import 'package:idlix/features/site_home.dart';
import 'package:idlix/features/spotlight.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/detail_controller.dart';
import 'package:idlix/tv/tv_appearance.dart';
import 'package:idlix/tv/tv_comments_page.dart';
import 'package:idlix/tv/tv_detail_page.dart';
import 'package:idlix/tv/tv_listing_page.dart';
import 'package:idlix/tv/tv_media.dart';
import 'package:idlix/tv/tv_search_page.dart';
import 'package:idlix/tv/tv_settings_page.dart';
import 'package:idlix/tv/tv_shell.dart';
import 'package:idlix/tv/tv_spotlight.dart';
import 'package:idlix/tv/tv_widgets.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:idlix/ui/comment_view.dart';
import 'package:idlix/ui/placeholders.dart';

import '../fake_my_list_api.dart';
import '../support.dart';

Future<void> _pumpTv(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(960, 540);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildTheme(tv: true), home: home));
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> _press(WidgetTester t, LogicalKeyboardKey k, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await t.sendKeyEvent(k);
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
  }
}

/// The nearest focusable widget of type [T] holding the focus.
T? _focused<T extends Widget>() =>
    FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<T>();

const _up = LogicalKeyboardKey.arrowUp, _down = LogicalKeyboardKey.arrowDown;
const _left = LogicalKeyboardKey.arrowLeft, _right = LogicalKeyboardKey.arrowRight;
const _ok = LogicalKeyboardKey.select;

HomeFeed _feed() => HomeFeed(
  const [FeedRow('First', false), FeedRow('Second', false, genre: 'action')],
  movies: ({int page = 1, String? sort, String? genre}) async =>
      MediaPage(items: titles(genre ?? 'm', 12)));

Widget _search(SearchRepository site) => Scaffold(body: TvLineTraversal(child: TvSearchPage(
  feed: SearchFeed(search: (q) async => titles(q, 3)), start: SearchStart(repository: site))));

void main() {
  setUp(resetStores);

  testWidgets('home: remote reaches hero, rows, far cards and the drawer', (t) async {
    await _pumpTv(t, TvShell(pageBuilder: (tab) => tab == TvTab.home
        ? TvFeedPage(const [], feed: _feed())
        : Center(child: Text('page ${tab.name}'))));
    expect(_focused<TvButton>()?.icon, Icons.play_arrow, reason: 'the banner is focused first');
    await t.pumpAndSettle();
    double rowsTop() => t.getRect(find.byType(TvRow).first).top;
    expect(rowsTop(), TvSpotlight.tall);
    await _press(t, _down);
    expect(_focused<TvPosterCard>()?.item.id, startsWith('m'));
    await t.pumpAndSettle();
    expect(rowsTop(), TvSpotlight.low, reason: 'the rows get more room');
    await _press(t, _right, 8);
    await t.pumpAndSettle();
    final far = _focused<TvPosterCard>()!.item.id;
    expect(int.parse(far.substring(1)), greaterThanOrEqualTo(8), reason: 'row scrolls');
    expect(t.getRect(find.byWidget(_focused<TvPosterCard>()!)).right, lessThanOrEqualTo(960));

    await _press(t, _down);
    expect(_focused<TvPosterCard>()?.item.id, startsWith('action'));
    await _press(t, _up, 2);
    expect(_focused<TvButton>(), isNotNull, reason: 'back on the banner');
    await t.pumpAndSettle();
    expect(rowsTop(), TvSpotlight.tall);

    await _press(t, _left, 3);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'nav home');
    // The drawer is open: its labels are visible.
    expect(find.descendant(of: find.byType(AnimatedContainer), matching: find.byType(Text)),
      findsWidgets);
    await _press(t, _right);
    expect(_focused<TvButton>()?.icon, Icons.play_arrow, reason: 'right returns to the page');
    await _press(t, _down, 6);
    expect(_focused<TvPosterCard>()?.item.id, startsWith('action'), reason: 'stops at the end');
    expect(t.takeException(), isNull);
  });

  testWidgets('home: the top follows the focused title and returns to the banner', (t) async {
    final site = StoryRepository();
    await _pumpTv(t, TvShell(pageBuilder: (tab) => tab == TvTab.home
        ? TvFeedPage(const [], feed: _feed(), spotlight: SpotlightFeed(repository: site))
        : const SizedBox()));
    await t.pumpAndSettle();
    Finder above(String text) =>
        find.descendant(of: find.byType(AnimatedSwitcher), matching: find.text(text));
    expect(above('m 1'), findsOneWidget);
    await _press(t, _down);
    for (var i = 0; i < 4; i++) {
      await t.sendKeyEvent(_right);
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(site.asked, isEmpty, reason: 'nothing is loaded while passing by');
    await t.pumpAndSettle(SpotlightFeed.rest);
    final reached = _focused<TvPosterCard>()!.item;
    expect(above(reached.title), findsOneWidget);
    expect(above('Story of ${reached.slug}'), findsOneWidget);
    expect(above('m 1'), findsNothing);
    expect(site.asked, [reached.slug]);
    await _press(t, _up);
    await t.pumpAndSettle();
    expect(above('m 1'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final speed in [16, 80, 200]) {
    testWidgets('home: no row is skipped at $speed ms per press', (t) async {
      await _pumpTv(t, TvShell(pageBuilder: (tab) => tab == TvTab.home
          ? TvFeedPage(const [], feed: _feed(),
              spotlight: SpotlightFeed(repository: StoryRepository()))
          : const SizedBox()));
      await t.pumpAndSettle();
      final path = <String>[];
      for (final key in [_down, _down, _up, _up, _down, _up, _down, _down]) {
        await t.sendKeyEvent(key);
        for (var ms = 0; ms < speed; ms += 16) {
          await t.pump(const Duration(milliseconds: 16));
        }
        path.add(_focused<TvPosterCard>()?.item.id ?? (_focused<TvButton>() == null ? '?' : 'banner'));
      }
      expect(path, ['m1', 'action1', 'm1', 'banner', 'm1', 'banner', 'm1', 'action1']);
      await t.pumpAndSettle(SpotlightFeed.rest);
    });
  }

  testWidgets('home: the focused card grows within its row', (t) async {
    await _pumpTv(t, TvShell(pageBuilder: (tab) => tab == TvTab.home
        ? TvFeedPage(const [], feed: _feed(),
            spotlight: SpotlightFeed(repository: StoryRepository()))
        : const SizedBox()));
    await t.pumpAndSettle();
    await _press(t, _down);
    await t.pumpAndSettle(SpotlightFeed.rest);
    Rect painted(Finder card) =>
        t.getRect(find.descendant(of: card, matching: find.byType(RepaintBoundary)).first);
    final card = find.byWidget(_focused<TvPosterCard>()!);
    expect(painted(card).width, closeTo(135 * TvGrow.scale, 0.01));
    final row = t.getRect(find.ancestor(of: card, matching: find.byType(ListView)).first);
    expect(painted(card).top, greaterThanOrEqualTo(row.top));
    expect(painted(card).bottom, lessThanOrEqualTo(row.bottom));
    await _press(t, _right);
    await t.pumpAndSettle(SpotlightFeed.rest);
    expect(painted(card).width, 135);
  });

  testWidgets('home: banner saves to My List, top 10 cards take the focus', (t) async {
    final api = FakeMyListApi();
    useMyList(api);
    await _pumpTv(t, TvShell(pageBuilder: (tab) => tab == TvTab.home
        ? TvFeedPage(const [], saved: [MyList.instance], feed: HomeFeed(
            [FeedRow.of('Top', () async => titles('Best', 10), ranked: true)],
            site: () async => SiteHome(featured: titles('Star', 1))))
        : const SizedBox()));
    await t.pumpAndSettle();
    await _press(t, _right);
    await _press(t, _ok);
    expect(_focused<TvButton>()?.label, S.current.inMyList);
    expect(api.sent, ['+Star1']);
    await _press(t, _down);
    expect(_focused<TvPosterCard>()?.item.id, 'Star1');
    await _press(t, _down);
    expect(_focused<TvPosterCard>()?.item.id, startsWith('Best'));
    await _press(t, _right, 10);
    await t.pumpAndSettle();
    expect(_focused<TvPosterCard>()?.item.id, 'Best10');
    expect(t.getRect(find.byWidget(_focused<TvPosterCard>()!)).right, lessThanOrEqualTo(960));
    expect(t.takeException(), isNull);
  });

  testWidgets('home: tiles and See all open a list that the remote can walk through', (t) async {
    Listing list(String name) => Listing(name, (page) async =>
        MediaPage(items: titles('$name$page-', 20), page: page, totalPages: 3));
    await _pumpTv(t, TvShell(pageBuilder: (tab) => tab == TvTab.home
        ? TvFeedPage(const [], feed: HomeFeed(
            [FeedRow.site('', (h) => h.above)],
            site: () async => SiteHome(featured: titles('Star', 1), above: [
              HomeSection('Networks', tiles: [HomeTile(list('HBO'))]),
              HomeSection('Christmas', items: titles('x', 2), more: list('Christmas')),
            ])))
        : const SizedBox()));
    await t.pumpAndSettle();
    await _press(t, _down);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(_focused<TvPosterCard>()?.item.id, 'HBO1-1');
    await _press(t, _down, 7);
    await t.pumpAndSettle();
    final reached = _focused<TvPosterCard>()!;
    expect(reached.item.id, startsWith('HBO2-'), reason: 'the next page is loaded in time');
    expect(t.getRect(find.byWidget(reached)).bottom, lessThanOrEqualTo(540));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(_focused<TvCard>(), isNotNull, reason: 'back on the tile');
    await _press(t, _down);
    await _press(t, _right, 3);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(_focused<TvPosterCard>()?.item.id, 'Christmas1-1');
    expect(t.takeException(), isNull);
  });

  testWidgets('home: My List can be reached, and used after its last title is gone', (t) async {
    final api = FakeMyListApi()..titles = titles('Saved', 1);
    useMyList(api, favourites: FakeMyListApi()..titles = titles('Loved', 1));
    await _pumpTv(t, TvShell(pageBuilder: (tab) => tab == TvTab.home
        ? TvFeedPage(const [], feed: _feed(), saved: [MyList.instance, Favourites.instance])
        : const SizedBox()));
    await t.pumpAndSettle();
    await _press(t, _down);
    expect(_focused<TvPosterCard>()?.item.title, 'Saved 1');
    await MyList.instance.toggle(MyList.instance.value.single);
    await t.pumpAndSettle();
    expect(find.widgetWithText(TvRow, S.current.myList), findsNothing);
    expect(find.widgetWithText(TvRow, S.current.favourites), findsOneWidget);
    await _press(t, _down);
    expect(_focused<TvPosterCard>() ?? _focused<TvButton>(), isNotNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('detail: resumes, opens the trailer and reaches similar titles', (t) async {
    catchLinks(t, works: 0);
    watch(1, 3, 100);
    watch(2, 1, 25);
    const args = DetailArgs(contentType: 'series', slug: 'show');
    final c = DetailController(args, repository: SeriesRepository());
    await _pumpTv(t, TvDetailPage(args, controller: c));
    await t.pumpAndSettle();
    final s = S.current;
    expect(_focused<TvButton>()?.label, '${s.resume} S2E1 • ${s.remainingMinutes(30)}');
    expect(find.text('Ben'), findsOneWidget);
    Future<void> opens(String label, String first) async {
      await _press(t, _ok);
      await t.pumpAndSettle();
      expect(find.byType(TvListingPage), findsOneWidget, reason: label);
      expect(_focused<TvPosterCard>()?.item.title, first);
      Navigator.of(t.element(find.byType(TvListingPage))).pop();
      await t.pumpAndSettle();
    }
    await _press(t, _up);
    expect(_focused<TvButton>()?.label, 'Ana');
    await opens('Ana', 'By 7 1');
    expect(_focused<TvButton>()?.label, 'Ana');
    await _press(t, _up);
    expect(_focused<TvButton>()?.label, 'Drama');
    await opens('Drama', 'Genre drama 1');
    await _press(t, _down, 2);
    expect(_focused<TvButton>()?.label, startsWith(s.resume));
    await _press(t, _right, 3);
    expect(_focused<TvButton>()?.label, s.trailer);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(find.text(s.trailerNotOpened), findsOneWidget);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(_focused<TvButton>()?.label, s.trailer);
    await _press(t, _down, 3);
    await t.pumpAndSettle();
    await _press(t, _left);
    await opens('Cleo', 'With 9 1');
    await _press(t, _down);
    await t.pumpAndSettle();
    expect(_focused<TvPosterCard>()?.item.title, startsWith('Like'));
    expect(t.getRect(find.byWidget(_focused<TvPosterCard>()!)).bottom, lessThanOrEqualTo(540));

    watch(2, 1, 100);
    await c.followHistory();
    await _press(t, _up, 5);
    await t.pumpAndSettle();
    expect(find.text('${s.play} S2E2'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('detail: standing, order and all comments with the remote', (t) async {
    const args = DetailArgs(contentType: 'series', slug: 'show');
    final c = DetailController(args, repository: SeriesRepository());
    await _pumpTv(t, TvDetailPage(args, controller: c));
    await t.pumpAndSettle();
    final s = S.current;
    for (final fact in [s.country('KR'), s.ongoing, s.rankToday(3, series: true), '2.6K']) {
      expect(find.text(fact), findsOneWidget, reason: fact);
    }
    await _press(t, _down);
    await _press(t, _right, 4);
    expect(_focused<TvButton>()?.label, s.newestFirst);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect((_focused<TvButton>()?.label, c.listedEpisodes.first.id), (s.oldestFirst, 's1e3'));

    await _press(t, _down, 4);
    await t.pumpAndSettle();
    expect(find.text('${s.comments} • 7 • ★ 9.1/10'), findsOneWidget);
    await _press(t, _left, 8);
    await _press(t, _right);
    await _press(t, _ok);
    await t.pumpAndSettle();
    Comment? comment() => switch (FocusManager.instance.primaryFocus?.context) {
      final BuildContext context => t.widgetList<CommentView>(find.descendant(
        of: find.byElementPredicate((e) => e == context), matching: find.byType(CommentView)))
          .firstOrNull?.comment,
      null => null,
    };
    expect(comment()?.id, 'show-2');
    await _press(t, _up);
    expect(_focused<TvButton>()?.label, s.moreReplies(2));
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(find.text('@Eve Reply 3'), findsOneWidget);
    await _press(t, _down, 6);
    await t.pumpAndSettle();
    expect(_focused<TvButton>()?.label, s.moreComments);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(find.text('About more, best'), findsOneWidget);
    await _press(t, _up, 12);
    await t.pumpAndSettle();
    expect(find.byType(TvCommentsPage), findsOneWidget);
    await _press(t, _left, 8);
    expect(_focused<TvButton>()?.label, s.wholeSeries);
    await _press(t, _right);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect((_focused<TvButton>()?.label, find.text('About s1e1, best').evaluate().length), ('S1E1', 1));
    await _press(t, _right, 2);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(find.text(s.noReviews), findsOneWidget);
    expect(c.comments.reviewsOnly, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('detail: My List is next to Play and explains a full list', (t) async {
    final api = FakeMyListApi();
    useMyList(api);
    await _pumpTv(t, TvDetailPage(
      const DetailArgs(contentType: 'movie', slug: 'film'),
      controller: DetailController(
        const DetailArgs(contentType: 'movie', slug: 'film'), repository: FilmRepository())));
    expect(_focused<TvButton>()?.icon, Icons.play_arrow);
    await _press(t, _right);
    expect(_focused<TvButton>()?.label, S.current.myList);
    await _press(t, _ok);
    expect((_focused<TvButton>()?.label, api.sent.last), (S.current.inMyList, '+f'));
    await _press(t, _ok);
    expect((_focused<TvButton>()?.label, api.sent.last), (S.current.myList, '-f'));
    api.limit = 0;
    await _press(t, _ok);
    expect(find.text(S.current.myListNotChanged(0)), findsOneWidget);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(_focused<TvButton>()?.label, S.current.myList);
    expect(t.takeException(), isNull);
  });

  testWidgets('detail: Favourite follows My List and keeps its own titles', (t) async {
    final api = FakeMyListApi(), favourites = FakeMyListApi();
    useMyList(api, favourites: favourites);
    await _pumpTv(t, TvDetailPage(
      const DetailArgs(contentType: 'movie', slug: 'film'),
      controller: DetailController(
        const DetailArgs(contentType: 'movie', slug: 'film'), repository: FilmRepository())));
    await _press(t, _right, 2);
    expect(_focused<TvButton>()?.label, S.current.favourite);
    await _press(t, _ok);
    expect(_focused<TvButton>()?.label, S.current.inFavourites);
    expect(favourites.sent, ['+f']);
    expect(api.sent, isEmpty);
    favourites.failing = true;
    await _press(t, _ok);
    expect(find.text(S.current.favouritesNotChangedTitle), findsOneWidget);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(_focused<TvButton>()?.label, S.current.inFavourites);
    expect(t.takeException(), isNull);
  });

  testWidgets('keys pressed while loading stay out of the drawer', (t) async {
    final answer = Completer<MediaPage>();
    await _pumpTv(t, TvShell(pageBuilder: (_) => TvFeedPage(const [], feed: HomeFeed(
      const [FeedRow('Row', false)],
      movies: ({int page = 1, String? sort, String? genre}) => answer.future))));
    final row = t.getTopLeft(find.text('Row'));
    expect(find.byType(Bone), findsWidgets);
    await _press(t, _down);
    answer.complete(MediaPage(items: titles('m', 3)));
    await t.pump();
    await t.pump();
    expect(find.byType(Bone), findsNothing);
    expect(t.getTopLeft(find.text('Row')), row);
    expect(_focused<TvButton>()?.icon, Icons.play_arrow);
  });

  testWidgets('drawer fits a short screen', (t) async {
    await _pumpTv(t, TvShell(pageBuilder: (_) => const SizedBox()));
    t.view.physicalSize = const Size(870, 402);
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('drawer switches pages and back returns home', (t) async {
    await _pumpTv(t, TvShell(pageBuilder: (tab) => Center(
      child: TvButton(label: 'in ${tab.name}', onPressed: () {}))));
    await _press(t, _right);
    await _press(t, _left, 2);
    // From wherever it landed, go to the last entry.
    await _press(t, _down, 8);
    await _press(t, _ok);
    expect(find.text('in settings'), findsOneWidget);
    expect(find.text('in home'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('in home'), findsOneWidget);
  });

  testWidgets('search: down leaves the field, OK on a tag searches', (t) async {
    await _pumpTv(t, _search(SearchRepository()));
    expect(FocusManager.instance.primaryFocus?.context?.widget, isNot(isA<TvButton>()));
    await _press(t, _down);
    expect(_focused<TvButton>()?.label, S.current.year);
    await _press(t, _down);
    expect(_focused<TvButton>()?.label, '1. harry potter');
    await _press(t, _ok);
    await t.pump(SearchFeed.debounce);
    await t.pump();
    expect(find.byType(TvPosterCard), findsNWidgets(3));
    await _press(t, _up);
    await _press(t, _down);
    expect(_focused<TvPosterCard>()?.item.id, 'harry potter1');
    expect(RecentSearches.instance.value, ['harry potter']);
    expect(t.takeException(), isNull);
  });

  testWidgets('search: the remote picks filters and never loses its place', (t) async {
    final site = SearchRepository();
    await _pumpTv(t, _search(site));
    await _press(t, _down);
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(_focused<TvButton>()?.label, S.current.filterAll);
    await _press(t, _down, 12);
    expect(_focused<TvButton>()?.label, '1979');
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(site.browsed, ['popular 1979 null null']);
    expect(_focused<TvButton>()?.label, '1979');
    await _press(t, _ok);
    await t.pumpAndSettle();
    expect(_focused<TvButton>()?.label, '1979');
    expect(find.byType(Dialog), findsOneWidget);
    await _press(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    await _press(t, _down);
    expect(_focused<TvPosterCard>()?.item.id, 'Match1');
    await _press(t, _up);
    await _press(t, _right, 3);
    expect(_focused<TvButton>()?.label, S.current.resetFilters);
    await _press(t, _ok);
    expect(_focused<TvButton>()?.label, S.current.year);
    expect(t.takeException(), isNull);
  });

  for (final speed in [0, 150, 400]) {
    testWidgets('search: hidden titles never take the focus, $speed ms per press', (t) async {
      await _pumpTv(t, _search(SearchRepository()..found = 40));
      Future<void> press(LogicalKeyboardKey key) async {
        await t.sendKeyEvent(key);
        for (var ms = 0; ms <= speed; ms += 16) {
          await t.pump(const Duration(milliseconds: 16));
        }
      }
      await press(_down);
      await press(_ok);
      await t.pumpAndSettle();
      await press(_down);
      await press(_ok);
      await t.pumpAndSettle();
      final path = <String?>[];
      for (final key in [
        _down, _down, _down, _up, _up, _up, _right, _right, _down, _down, _up, _left, _up,
      ]) {
        await press(key);
        path.add(_focused<TvPosterCard>()?.item.id ?? _focused<TvButton>()?.label);
      }
      expect(path, [
        'Match1', 'Match7', 'Match13', 'Match7', 'Match1', '2023', S.current.countryFilter,
        S.current.network, 'Match3', 'Match9', 'Match3', 'Match2', S.current.countryFilter,
      ]);
    });
  }

  testWidgets('search: clearing recent searches keeps the focus on the page', (t) async {
    RecentSearches.instance.add('old');
    await _pumpTv(t, _search(SearchRepository()));
    await _press(t, _down, 2);
    expect(_focused<TvButton>()?.label, 'old');
    await _press(t, _right);
    await _press(t, _ok);
    expect(RecentSearches.instance.value, isEmpty);
    expect(_focused<TvButton>()?.label, S.current.year);
  });

  testWidgets('position editor: arrows move, OK saves', (t) async {
    var closed = 0;
    await _pumpTv(t, Scaffold(body: TvPositionEditor(onClose: () => closed++)));
    await _press(t, _up, 5);
    await _press(t, _left, 3);
    expect(PlayerAppearanceStore.instance.value.posY, PlayerAppearance.defaultPosY);
    await _press(t, _ok);
    expect(closed, 1);
    final a = PlayerAppearanceStore.instance.value;
    expect(a.posY, closeTo(PlayerAppearance.defaultPosY - 0.05, 0.001));
    expect(a.posX, lessThan(0.48));
  });

  testWidgets('position editor: back asks before dropping changes', (t) async {
    var closed = 0;
    await _pumpTv(t, Scaffold(body: TvPositionEditor(onClose: () => closed++)));
    await _press(t, _up);
    await t.binding.handlePopRoute();
    await t.pump(const Duration(milliseconds: 300));
    expect(closed, 0);
    expect(find.byType(AlertDialog), findsOneWidget);
    await _press(t, _left);
    await _press(t, _ok);
    await t.pump(const Duration(milliseconds: 300));
    expect(closed, 1);
    expect(PlayerAppearanceStore.instance.value.posY, PlayerAppearance.defaultPosY);
  });

  testWidgets('settings: every control can be reached and nothing overflows', (t) async {
    await _pumpTv(t, Scaffold(body: TvSettingsPage(onOpenAccount: () {})));
    final seen = <String>{};
    for (var i = 0; i < 30; i++) {
      await _press(t, _down);
      final b = _focused<TvButton>();
      if (b != null) seen.add(b.label);
    }
    expect(seen.length, greaterThan(6));
    expect(_focused<TvButton>()?.icon, Icons.save, reason: 'ends on Save all');
    expect(t.takeException(), isNull);
  });
}
