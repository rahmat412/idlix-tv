import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/repository/notifications.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/detail_page.dart';
import 'package:idlix/mobile/home_page.dart';
import 'package:idlix/mobile/notifications_page.dart';
import 'package:idlix/tv/tv_detail_page.dart';
import 'package:idlix/tv/tv_notifications_page.dart';
import 'package:idlix/tv/tv_shell.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_notifications_api.dart';
import '../support.dart';

void main() {
  setUp(resetStores);
  final s = S.current;
  late FakeNotificationsApi api;

  Future<void> pump(WidgetTester t, Widget home, {Size size = const Size(360, 740), double textScale = 1, bool tv = false, bool signedIn = true}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    api = FakeNotificationsApi();
    final all = Notifications.instance = Notifications(api: api)..start();
    if (signedIn) AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u', username: 'u'));
    addTearDown(() {
      AuthSessionStore.instance.setGuest();
      all.dispose();
      Notifications.instance = Notifications();
    });
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(tv: tv),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
      home: Scaffold(body: home)));
    await t.pumpAndSettle();
  }

  testWidgets('guests see no bell', (t) async {
    await pump(t, const HomeHeader(), signedIn: false);
    expect(find.byTooltip(s.notifications), findsNothing);
    expect(find.byTooltip(s.account), findsOneWidget);
  });

  for (final (size, scale) in [
    (const Size(360, 740), 1.0), (const Size(360, 740), 1.6), (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('the bell counts, and opens a list that opens titles at $size (text x$scale)', (t) async {
      await pump(t, const HomeHeader(), size: size, textScale: scale);
      expect(find.text('2'), findsOneWidget);
      await t.tap(find.byTooltip(s.notifications));
      await t.pumpAndSettle();
      expect(find.text(s.today), findsOneWidget);
      expect(find.text(s.repliedToYou('Eve')), findsOneWidget);
      expect(find.text('Older news'), findsOneWidget);
      expect(api.reads, 1);
      expect(t.takeException(), isNull);
      await t.tap(find.text('New episode: Show'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      final args = t.widget<DetailPage>(find.byType(DetailPage)).args;
      expect((args.slug, args.season, args.episode), ('show', 2, 1));
      t.state<NavigatorState>(find.byType(Navigator)).popUntil((route) => route.isFirst);
      await t.pumpAndSettle();
      expect(find.text('2'), findsNothing);
    });
  }

  testWidgets('says that there is nothing only once that is known', (t) async {
    await pump(t, const SizedBox());
    api.newest = const [];
    t.state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const NotificationsPage()));
    await t.pump();
    expect(find.text(s.noNotifications), findsNothing);
    await t.pumpAndSettle();
    expect(find.text(s.noNotifications), findsOneWidget);
  });

  testWidgets('says when nothing loaded and tries again', (t) async {
    await pump(t, const SizedBox());
    api.failing = true;
    t.state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const NotificationsPage()));
    await t.pumpAndSettle();
    expect(find.text(s.notificationsNotLoaded), findsOneWidget);
    api.failing = false;
    await t.tap(find.text(s.retry));
    await t.pumpAndSettle();
    expect(find.text('New episode: Show'), findsOneWidget);
  });

  testWidgets('a remote walks through the list and opens a title', (t) async {
    await pump(t, const TvNotificationsPage(), size: const Size(960, 540), tv: true);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pumpAndSettle();
    expect(find.byType(TvDetailPage), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(t.widget<TvDetailPage>(find.byType(TvDetailPage)).args.episode, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('the TV menu marks the account while something is unread', (t) async {
    await pump(t, TvShell(pageBuilder: (_) => const SizedBox()), size: const Size(960, 540), tv: true);
    Badge mark() => t.widget<Badge>(find.byType(Badge));
    expect(mark().isLabelVisible, true);
    await Notifications.instance.open();
    await t.pump();
    expect(mark().isLabelVisible, false);
  });
}
