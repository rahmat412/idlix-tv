import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/features/home_feed.dart';
import 'package:idlix/features/search_start.dart';
import 'package:idlix/features/site_home.dart';
import 'package:idlix/features/spotlight.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/card_row.dart';
import 'package:idlix/mobile/detail_controller.dart';
import 'package:idlix/mobile/home_page.dart';
import 'package:idlix/mobile/hover_preview.dart';
import 'package:idlix/mobile/media_widgets.dart';
import 'package:idlix/mobile/mobile_shell.dart';
import 'package:idlix/mobile/search_page.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:idlix/ui/ranked.dart';
import 'package:idlix/ui/tile_art.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_my_list_api.dart';
import '../support.dart';

Future<void> _pump(WidgetTester t, Size size, Widget page) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(), home: page is MobileShell ? page : Scaffold(body: page)));
  await t.pump(const Duration(milliseconds: 300));
}

Future<TestGesture> _mouse(WidgetTester t) async {
  final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  return mouse;
}

HomePage _home() => HomePage(onOpenDownloads: () {}, feed: HomeFeed(
  [
    FeedRow.site('', (h) => h.above),
    FeedRow.of('Top', () async => titles('Best', 10), ranked: true),
    FeedRow.of('New', () async => titles('New', 20)),
  ],
  site: () async => SiteHome(above: [
    HomeSection('Networks', tiles: [
      for (var i = 0; i < 12; i++)
        HomeTile(Listing('Net $i', (_) async => const MediaPage(items: [])), color: Colors.blue),
    ]),
  ])));

void main() {
  late StoryRepository site;
  setUp(() async {
    await resetStores();
    site = StoryRepository();
    HoverPreview.feed = SpotlightFeed(repository: site, rest: HoverPreview.rest);
  });

  testWidgets('pages start right below the title bar of a Mac', (t) async {
    t.view.physicalSize = const Size(1100, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (_, app) => MediaQuery(
        data: const MediaQueryData(size: Size(1100, 760), padding: EdgeInsets.only(top: 32)),
        child: app!),
      home: MobileShell(pageBuilder: (_) => const SafeArea(
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(padding: EdgeInsets.all(12), child: Text('first line')))))));
    await t.pump();
    expect(t.getTopLeft(find.text('first line')).dy, 32);
    expect(t.getTopLeft(find.bySemanticsLabel(S.current.appName)).dy, greaterThanOrEqualTo(32));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('top searches use both halves of a wide window', (t) async {
    await _pump(t, const Size(1100, 760), SearchPage(
      start: SearchStart(repository: SearchRepository())));
    await t.pump();
    final tiles = [for (final e in find.byType(ListTile).evaluate()) t.getRect(find.byWidget(e.widget))];
    expect({for (final r in tiles) r.left}, {0, 550});
    expect({for (final r in tiles) r.width}, {550});
    expect(t.takeException(), isNull);
  });

  testWidgets('resizing swaps the menu and keeps the open page as it was', (t) async {
    final built = <int>[];
    await _pump(t, const Size(1100, 760), MobileShell(pageBuilder: (i) {
      built.add(i);
      return Column(children: [
        Text('page $i'), if (i == 3) const TextField(),
      ]);
    }));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byTooltip(S.current.account), findsOneWidget);
    expect(find.byTooltip(S.current.settings), findsOneWidget);
    await t.tap(find.text(S.current.search));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'dune');
    for (final (width, wide) in [(420.0, false), (1400.0, true), (699.0, false)]) {
      t.view.physicalSize = Size(width, 760);
      await t.pumpAndSettle();
      expect(find.byType(NavigationRail), wide ? findsOneWidget : findsNothing);
      expect(find.byType(NavigationBar), wide ? findsNothing : findsOneWidget);
      expect(find.text('dune'), findsOneWidget);
    }
    expect(built.toSet(), {0, 3});
    expect(t.takeException(), isNull);
  });

  testWidgets('every entry of the side menu can be reached in a low window', (t) async {
    await _pump(t, const Size(900, 300), MobileShell(pageBuilder: (i) => Text('page $i')));
    await t.ensureVisible(find.byTooltip(S.current.settings));
    await t.pumpAndSettle();
    expect(t.getRect(find.byTooltip(S.current.settings)).bottom, lessThanOrEqualTo(300));
    expect(t.takeException(), isNull);
  });

  for (final width in [700.0, 1012.0, 1366.0, 1920.0, 2560.0]) {
    testWidgets('whole cards fill a row of $width', (t) async {
      WatchHistoryStore.instance
        ..recordStart(contentId: 'h', contentType: 'movie', title: 'Halfway')
        ..updateProgress('h', 1200000, 6000000);
      await _pump(t, Size(width, 3000), _home());
      final margin = homeMargin(t.element(find.byType(HomePage)));
      expect(t.getRect(find.byType(HistoryCard)).left, margin);
      for (final type in [TileArt, PosterCard]) {
        final cards = find.byWidgetPredicate(
          (w) => w.runtimeType == type && (w is! PosterCard || w.item.id.startsWith('New')));
        final sides = [for (final e in cards.evaluate())
          (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dx + e.size!.width];
        expect(sides.any((x) => (x - (width - margin)).abs() < 0.01), isTrue, reason: '$type');
      }
      expect(find.byType(Ranked), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a mouse turns a row page by page with arrows', (t) async {
    await _pump(t, const Size(1200, 700), CardRow(
      count: 14, width: 100, wideWidth: 170, height: (w) => w,
      builder: (i, w) => SizedBox(width: w, child: Text('$i'))));
    Finder arrow(IconData icon) => find.widgetWithIcon(IconButton, icon);
    expect(arrow(Icons.chevron_right), findsNothing);
    final mouse = await _mouse(t);
    await mouse.moveTo(t.getCenter(find.text('2')));
    await t.pump();
    expect(arrow(Icons.chevron_left), findsNothing);
    final start = t.getTopLeft(find.text('0')).dx;
    await t.tap(arrow(Icons.chevron_right));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('6')).dx, closeTo(start, 0.01));
    await t.tap(arrow(Icons.chevron_right));
    await t.pumpAndSettle();
    expect(arrow(Icons.chevron_right), findsNothing);
    await t.tap(arrow(Icons.chevron_left));
    await t.pumpAndSettle();
    await t.tap(arrow(Icons.chevron_left));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('0')).dx, start);
  });

  group('preview', () {
    final opened = <DetailArgs>[];
    setUp(opened.clear);

    Widget page() => ListView(children: [
      SizedBox(
        height: 300,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final m in titles('Film', 12))
            HoverPreview(m, onOpen: opened.add, child: InkWell(
              onTap: () => opened.add(DetailArgs.media(m)),
              child: SizedBox(width: 160, height: 280, child: Text(m.title)))),
        ])),
      const SizedBox(height: 2000),
    ]);
    Finder story(int n) => find.text('Story of Film-$n');

    testWidgets('opens after a rest, not while passing by, and closes on leaving', (t) async {
      await _pump(t, const Size(1200, 700), page());
      final mouse = await _mouse(t);
      for (final n in [1, 2, 3]) {
        await mouse.moveTo(t.getCenter(find.text('Film $n')));
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(site.asked, isEmpty);
      await t.pumpAndSettle(HoverPreview.rest);
      expect(story(3), findsOneWidget);
      expect(site.asked, ['Film-3']);

      await mouse.moveTo(t.getCenter(find.byTooltip(S.current.moreInfo)));
      await t.pumpAndSettle(HoverPreview.rest);
      expect(story(3), findsOneWidget, reason: 'a neighbour below the preview stays out of it');
      await mouse.moveTo(const Offset(600, 650));
      await t.pumpAndSettle(HoverPreview.rest);
      expect(story(3), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('plays, opens and saves its own title', (t) async {
      final api = FakeMyListApi(), favourites = FakeMyListApi();
      useMyList(api, favourites: favourites);
      await _pump(t, const Size(1200, 700), page());
      final mouse = await _mouse(t);
      Future<void> point() async {
        await mouse.moveTo(const Offset(600, 650));
        await t.pump();
        await mouse.moveTo(t.getCenter(find.text('Film 3')));
        await t.pumpAndSettle(HoverPreview.rest);
      }
      await point();
      await t.tap(find.byIcon(Icons.add));
      await t.pumpAndSettle();
      expect(api.sent, ['+Film3']);
      expect(find.byIcon(Icons.check), findsOneWidget);
      await t.tap(find.byTooltip(S.current.favourite));
      await t.pumpAndSettle();
      expect(favourites.sent, ['+Film3']);
      expect(find.byTooltip(S.current.inFavourites), findsOneWidget);
      expect(opened, isEmpty);
      for (final (target, plays) in [
        (find.text(S.current.play), true), (story(3), false),
        (find.byTooltip(S.current.moreInfo), false),
      ]) {
        opened.clear();
        await point();
        await t.tap(target);
        await t.pumpAndSettle();
        expect([for (final o in opened) (o.slug, o.autoPlay)], [('Film-3', plays)]);
        expect(story(3), findsNothing);
      }
    });

    for (final trackpad in [false, true]) {
      testWidgets('lets a ${trackpad ? 'trackpad' : 'wheel'} scroll the page, and closes', (t) async {
        await _pump(t, const Size(1200, 700), page());
        final mouse = await _mouse(t);
        await mouse.moveTo(t.getCenter(find.text('Film 2')));
        await t.pumpAndSettle(HoverPreview.rest);
        expect(story(2), findsOneWidget);
        final at = t.getCenter(find.text(S.current.play));
        if (trackpad) {
          final fingers = await t.createGesture(kind: PointerDeviceKind.trackpad);
          await fingers.panZoomStart(at);
          for (var y = 30.0; y <= 180; y += 30) {
            await fingers.panZoomUpdate(at, pan: Offset(0, -y));
            await t.pump(const Duration(milliseconds: 16));
          }
          await fingers.panZoomEnd();
        } else {
          await t.sendEventToBinding(
            PointerScrollEvent(position: at, scrollDelta: const Offset(0, 90)));
        }
        await t.pumpAndSettle(HoverPreview.rest);
        final scrolled = t.state<ScrollableState>(find.byType(Scrollable).first).position;
        expect(scrolled.pixels, greaterThanOrEqualTo(90));
        expect(story(2), findsNothing);
      });
    }

    testWidgets('stays inside the window', (t) async {
      for (final size in [const Size(1200, 700), const Size(420, 600)]) {
        await _pump(t, size, page());
        final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset(size.width - 20, 100));
        await mouse.moveTo(Offset(size.width - 25, 120));
        await t.pumpAndSettle(HoverPreview.rest);
        final preview = t.getRect(
          find.byWidgetPredicate((w) => w is Material && w.elevation == 16));
        expect(preview.width, 320);
        expect((Offset.zero & size).intersect(preview), preview);
        await mouse.removePointer();
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('does not appear for a finger, or once its card is gone', (t) async {
      await _pump(t, const Size(1200, 700), page());
      await t.tap(find.text('Film 1'));
      await t.pumpAndSettle(HoverPreview.rest);
      expect(site.asked, isEmpty);
      final mouse = await _mouse(t);
      await mouse.moveTo(t.getCenter(find.text('Film 2')));
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle(HoverPreview.rest);
      expect(site.asked, isEmpty);
      expect(t.takeException(), isNull);
    });
  });
}
