import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/ui/trailer.dart';
import 'package:idlix/ui/trailer_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../support.dart';

const _link = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';

Future<void> _open(WidgetTester t, {String url = _link}) async {
  await t.pumpWidget(MaterialApp(home: Builder(builder: (context) => TextButton(
    onPressed: () => openTrailer(context, title: 'Film', url: url),
    child: const Text('open')))));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  final s = S.current;

  test('finds the video in every form of link', () {
    for (final url in [
      _link,
      'https://m.youtube.com/watch?app=desktop&v=dQw4w9WgXcQ',
      'https://youtu.be/dQw4w9WgXcQ?t=3',
      'https://www.youtube.com/embed/dQw4w9WgXcQ',
      'https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ',
      'https://youtube.com/shorts/dQw4w9WgXcQ',
    ]) {
      expect(youTubeId(url), 'dQw4w9WgXcQ', reason: url);
    }
    for (final url in [
      'https://vimeo.com/1234', 'https://www.youtube.com/', 'https://www.youtube.com/@channel',
      'https://www.youtube.com/watch?v="</script>', 'https://example.com/watch?v=dQw4w9WgXcQ',
    ]) {
      expect(youTubeId(url), isNull, reason: url);
    }
  });

  testWidgets('plays in the app and closes at the end', (t) async {
    final links = catchLinks(t);
    final web = FakeWebView();
    await _open(t);
    expect(find.text('Film'), findsOneWidget);
    expect(web.html, contains('videoId: "dQw4w9WgXcQ"'));
    expect(web.address, 'https://com.idlix.app');
    web.say('ready');
    await t.pump(const Duration(minutes: 1));
    expect(find.text(s.trailerNotPlayable), findsNothing);
    web.say('ended');
    await t.pumpAndSettle();
    expect(find.byType(TrailerPage), findsNothing);
    expect(web.address, 'about:blank');
    expect(links, isEmpty);
  });

  testWidgets('keys pause and skip', (t) async {
    final web = FakeWebView();
    await _open(t);
    web.say('ready');
    for (final key in [
      LogicalKeyboardKey.select, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight,
    ]) {
      await t.sendKeyEvent(key);
    }
    expect(web.scripts, ['toggle()', 'skip(-10)', 'skip(10)']);
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    expect(web.scripts.last, 'pause()');
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(TrailerPage), findsNothing);
  });

  testWidgets('offers YouTube when the owner blocks embedding', (t) async {
    final links = catchLinks(t);
    final web = FakeWebView();
    await _open(t);
    web.say('error 150');
    await t.pumpAndSettle();
    expect(find.text(s.trailerNotPlayable), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(links, [_link]);
    expect(find.byType(TrailerPage), findsNothing);
  });

  testWidgets('gives up when nothing loads', (t) async {
    FakeWebView();
    await _open(t);
    await t.pump(const Duration(seconds: 21));
    expect(find.text(s.trailerNotPlayable), findsOneWidget);
    await t.tap(find.text(s.back));
    await t.pumpAndSettle();
    expect(find.byType(TrailerPage), findsNothing);
  });

  testWidgets('links in the player open outside', (t) async {
    final links = catchLinks(t);
    final web = FakeWebView();
    await _open(t);
    Future<NavigationDecision> go(String url, {bool main = true}) async =>
        web.navigate(NavigationRequest(url: url, isMainFrame: main));
    expect(await go('https://com.idlix.app/'), NavigationDecision.navigate);
    expect(await go('https://www.youtube.com/embed/x', main: false), NavigationDecision.navigate);
    expect(links, isEmpty);
    expect(await go(_link), NavigationDecision.prevent);
    expect(links, [_link]);
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
  });

  testWidgets('fits a phone on its side', (t) async {
    t.view.physicalSize = const Size(800, 360);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    FakeWebView();
    await _open(t);
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(WebViewWidget)).height, greaterThan(340));
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
  });

  testWidgets('other links, and Linux, use the browser', (t) async {
    final links = catchLinks(t, works: 2);
    await _open(t, url: 'https://vimeo.com/1234');
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await _open(t);
    debugDefaultTargetPlatformOverride = null;
    expect(links, ['https://vimeo.com/1234', _link]);
  });
}
