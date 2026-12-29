import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/comment.dart';
import 'package:idlix/core/net/api_client.dart';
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
}
