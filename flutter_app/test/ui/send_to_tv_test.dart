import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/hls/hls_proxy.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/player_view.dart';
import 'package:idlix/mobile/send_to_tv_sheet.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/playback/player_engine.dart';
import 'package:idlix/playback/tv_sender.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support.dart';
import 'fake_video.dart';

void main() {
  final s = S.current;
  late FakeVideo video;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    (await HlsProxy.instance.openSession('http://127.0.0.1:9/x.m3u8')).close();
  });
  setUp(() async {
    await resetStores();
    VideoPlayerPlatform.instance = video = FakeVideo();
  });

  Future<PlayerEngine> open(WidgetTester t, String url, {TvSend? send, double textScale = 1}) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = PlaybackSession(sources: PlaybackSources(
      resolve: (_, _, _, _) async => ResolvedPlayback(hlsMasterUrl: url)));
    final engine = PlayerEngine(session);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
      home: Scaffold(body: Builder(builder: (c) => Column(children: [
        SizedBox(height: 203, child: MobilePlayerView(
          engine: engine, fullscreen: false, title: 'Film',
          onToggleFullscreen: () {}, onBack: () {}, onPlayIdle: () {}, onEditPosition: () {})),
        if (send != null)
          TextButton(
            onPressed: () => showSendToTv(c, engine, title: 'Film', send: send),
            child: const Text('send')),
      ])))));
    await session.play(const PlaybackTarget(contentId: 'm', contentType: 'movie', title: 'Film'));
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(session.error, isNull);
    expect(video.playing, isTrue);
    return engine;
  }

  Future<void> close(WidgetTester t, PlayerEngine engine) async {
    await t.pumpWidget(const SizedBox());
    engine.dispose();
    await t.pump(const Duration(seconds: 6));
  }

  IconButton button(WidgetTester t) => t.widget(find.ancestor(
    of: find.byIcon(Icons.connected_tv, skipOffstage: false), matching: find.byType(IconButton)));

  testWidgets('the player offers it for internet streams only', (t) async {
    var engine = await open(t, 'https://cdn.invalid/a.m3u8');
    expect(button(t).onPressed, isNotNull);
    expect(t.takeException(), isNull);
    await close(t, engine);
    engine = await open(t, 'http://127.0.0.1:9/a.m3u8');
    expect(button(t).onPressed, isNull);
    await close(t, engine);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('explains mistakes, then sends and pauses (text x$scale)', (t) async {
      final calls = <(String, String, String, String)>[];
      final answers = [TvSendResult.wrongCode, TvSendResult.unreachable, TvSendResult.sent];
      final engine = await open(t, 'https://cdn.invalid/a.m3u8?t=1', textScale: scale,
        send: ({required address, required code, required url, required title}) async {
          calls.add((address, code, url, title));
          return answers.removeAt(0);
        });
      await t.tap(find.text('send'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      final go = find.widgetWithText(FilledButton, s.sendToTv);
      Future<void> submit() async {
        await t.ensureVisible(go);
        await t.pump();
        await t.tap(go);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
      }

      await submit();
      expect(find.text(s.tvAddressInvalid), findsOneWidget);
      expect(find.text(s.tvCodeInvalid), findsOneWidget);
      expect(calls, isEmpty);

      await t.enterText(find.byType(TextField).first, '192.168.1.20');
      await t.enterText(find.byType(TextField).last, '12a3456789');
      await submit();
      expect(calls, [('192.168.1.20', '123456', 'https://cdn.invalid/a.m3u8?t=1', 'Film')]);
      expect(find.text(s.tvCodeWrong), findsOneWidget);
      await submit();
      expect(find.text(s.tvUnreachable), findsOneWidget);
      expect(video.playing, isTrue);

      await submit();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byType(TextField), findsNothing);
      expect(find.text(s.sentToTv), findsOneWidget);
      expect(video.playing, isFalse);
      expect(t.takeException(), isNull);
      await close(t, engine);
    });
  }

  testWidgets('remembers the last address', (t) async {
    await Prefs.instance.setString('tv_address', '10.0.0.9');
    final engine = await open(t, 'https://cdn.invalid/a.m3u8',
      send: ({required address, required code, required url, required title}) async =>
          TvSendResult.sent);
    await t.tap(find.text('send'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.widgetWithText(TextField, '10.0.0.9'), findsOneWidget);
    await close(t, engine);
  });
}
