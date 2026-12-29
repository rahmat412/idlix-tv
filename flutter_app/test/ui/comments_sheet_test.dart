import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/comment.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/features/comments_feed.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/comments_sheet.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart';

const _show = (type: 'tv_series', id: 'x', label: 'Whole series');

class _Repository extends SeriesRepository {
  int asked = 0;
  bool failing = false;
  final sent = <String>[];

  void _take(String request) {
    sent.add(request);
    if (failing) throw const HttpStatusException(403, 'Please wait a minute');
  }

  @override
  Future<void> likeComment(String id, {required bool liked}) async => _take('like $id $liked');
  @override
  Future<void> editComment(String id, String text) async => _take('edit $id $text');
  @override
  Future<void> deleteComment(String id) async => _take('delete $id');
  @override
  Future<Comment> postComment({
    required String type, required String id, required String text,
    int? rating, Comment? replyTo, bool nested = false,
  }) async {
    _take('post $text $rating ${replyTo?.id}');
    return Comment(id: replyTo == null ? 'new' : 'reply', text: text, author: 'Me', userId: 'me', rating: rating);
  }

  @override
  Future<CommentPage> comments({
    required String type, required String id, required String sort,
    required bool reviewsOnly, required int limit, String? after,
  }) async {
    asked++;
    if (failing) throw const HttpStatusException(503);
    final from = after == null ? 0 : int.parse(after);
    return CommentPage(
      comments: [
        for (var i = from; i < from + 20; i++)
          Comment(id: '$i', text: 'Text $i', author: 'Author $i', replyCount: i == 1 ? 3 : 0),
      ],
      total: 40, next: from == 0 ? '20' : null);
  }
}

void main() {
  late _Repository site;
  late CommentsFeed feed;
  final s = S.current;

  Future<void> open(WidgetTester t, Size size, {double height = 0.7, double textScale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    site = _Repository();
    feed = CommentsFeed(site)..show(target: _show);
    addTearDown(feed.dispose);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
      home: Scaffold(body: Align(
        alignment: Alignment.topLeft,
        child: Builder(builder: (context) => CommentsCard(feed, onOpen: () =>
          showComments(context, feed, targets: () => const [_show], height: height)))))));
    await t.pump();
    expect(find.text('Text 0'), findsOneWidget);
    expect(find.text('Text 1'), findsNothing);
    await t.tap(find.text('Text 0'));
    await t.pumpAndSettle();
  }

  for (final (size, scale) in [
    (const Size(360, 740), 1.0), (const Size(360, 740), 1.6), (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('slides up from the bottom and loads on by itself at $size (text x$scale)',
      (t) async {
        await open(t, size, textScale: scale);
        final sheet = t.getRect(find.byType(DraggableScrollableSheet));
        expect(sheet.bottom, size.height);
        expect(sheet.top, closeTo(size.height * 0.3, 1));
        expect(sheet.width, size.width > 720 ? 720 : size.width);
        expect(site.asked, 1);
        final list = find.descendant(
          of: find.byType(DraggableScrollableSheet), matching: find.byType(Scrollable)).first;
        await t.scrollUntilVisible(find.text('Text 39'), 300, scrollable: list);
        expect(site.asked, 2);
        expect(t.getTopLeft(find.byTooltip('Close')).dy, greaterThan(size.height * 0.3 - 1));
        expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('Close'));
        await t.pumpAndSettle();
        expect(find.byType(DraggableScrollableSheet), findsNothing);
      });
  }

  testWidgets('dragging down or tapping beside it closes it', (t) async {
    await open(t, const Size(360, 740));
    await t.fling(find.text(s.reviews), const Offset(0, 500), 1500);
    await t.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsNothing);
    await t.tap(find.text('Text 0'));
    await t.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    await t.tapAt(const Offset(180, 160), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsNothing);
  });

  testWidgets('a failure waits for another try', (t) async {
    await open(t, const Size(360, 740));
    site.failing = true;
    await t.tap(find.text(s.reviews));
    await t.pumpAndSettle();
    expect(find.text(s.commentsNotLoaded).hitTestable(), findsOneWidget);
    expect(site.asked, 2);
    site.failing = false;
    await t.tap(find.text(s.retry));
    await t.pumpAndSettle();
    expect(find.text('Text 1').hitTestable(), findsOneWidget);
  });

  Finder inSheet(Finder f) =>
      find.descendant(of: find.byType(DraggableScrollableSheet), matching: f);

  for (final (size, scale) in [(const Size(360, 740), 1.0), (const Size(360, 740), 1.6)]) {
    testWidgets('likes, writes, rates, replies, changes and deletes (text x$scale)', (t) async {
      await resetStores();
      AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'me'));
      addTearDown(AuthSessionStore.instance.setGuest);
      await open(t, size, height: 0.9, textScale: scale);
      await t.tap(inSheet(find.text(s.like)).first);
      await t.pumpAndSettle();
      expect(site.sent, ['like 0 true']);
      expect(inSheet(find.byIcon(Icons.favorite)), findsOneWidget);

      await t.tap(find.text(s.addComment));
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, s.postComment)).onPressed, isNull);
      await t.enterText(find.byType(TextField), 'Mine');
      await t.tap(find.bySemanticsLabel(s.rate(8)));
      await t.pump();
      expect(find.text('8/10'), findsOneWidget);
      expect(t.getRect(find.widgetWithText(FilledButton, s.postComment)).bottom, lessThan(440));
      site.failing = true;
      await t.tap(find.text(s.postComment));
      await t.pumpAndSettle();
      expect(find.text('Please wait a minute'), findsOneWidget);
      await t.tap(find.text(s.cancel));
      await t.pumpAndSettle();
      site.failing = false;
      await t.tap(find.text(s.addComment));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'Mine');
      await t.tap(find.text(s.postComment));
      await t.pumpAndSettle();
      t.view.viewInsets = FakeViewPadding.zero;
      await t.pumpAndSettle();
      expect(inSheet(find.text('Mine')), findsOneWidget);

      await t.tap(inSheet(find.text(s.reply)).at(1));
      await t.pumpAndSettle();
      expect(find.text(s.replyTo('Author 0')), findsOneWidget);
      expect(find.bySemanticsLabel(s.rate(8)), findsNothing);
      await t.enterText(find.byType(TextField), 'Answer');
      await t.pump();
      await t.tap(find.text(s.postComment));
      await t.pumpAndSettle();

      final menu = inSheet(find.byType(PopupMenuButton<bool>)).first;
      await t.tap(menu);
      await t.pumpAndSettle();
      await t.tap(find.text(s.edit));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Changed');
      await t.pump();
      await t.tap(find.text(s.save));
      await t.pumpAndSettle();
      expect(inSheet(find.text('Changed')), findsOneWidget);
      await t.tap(menu);
      await t.pumpAndSettle();
      await t.tap(find.text(s.delete));
      await t.pumpAndSettle();
      expect(find.text(s.deleteCommentTitle), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, s.delete));
      await t.pumpAndSettle();
      expect(inSheet(find.text('Changed')), findsNothing);
      expect(site.sent.skip(1), [
        'post Mine 8 null', 'post Mine null null', 'post Answer null 0',
        'edit new Changed', 'delete new',
      ]);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('without an account it offers to sign in', (t) async {
    await resetStores();
    await open(t, const Size(360, 740));
    await t.tap(inSheet(find.text(s.like)).first);
    await t.pumpAndSettle();
    expect(find.text(s.signInToComment), findsOneWidget);
    await t.tap(find.text(s.cancel));
    await t.pumpAndSettle();
    await t.tap(find.text(s.addComment));
    await t.pumpAndSettle();
    expect(find.text(s.signInToComment), findsOneWidget);
    expect(site.sent, isEmpty);
  });
}
