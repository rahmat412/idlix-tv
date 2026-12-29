import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/hls/hls_proxy.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/repository/idlix_repository.dart';
import 'package:idlix/core/store/player_settings_store.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/mobile/detail_controller.dart';
import 'package:idlix/mobile/detail_page.dart';
import 'package:idlix/mobile/player_timeline.dart';
import 'package:idlix/mobile/player_view.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:idlix/ui/net_image.dart';
import 'package:idlix/ui/starting_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support.dart';
import 'fake_video.dart';

const _computer = TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.windows});
const _phone = TargetPlatformVariant({TargetPlatform.android});

void main() {
  late FakeVideo video;
  late PlaybackSession session;
  void Function(int)? countdown;
  var windowButtons = true;
  final s = S.current;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    (await HlsProxy.instance.openSession('http://127.0.0.1:9/x.m3u8')).close();
  });

  setUp(() async {
    await resetStores();
    VideoPlayerPlatform.instance = video = FakeVideo();
  });

  Future<void> settle(WidgetTester t, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<DetailController> open(WidgetTester t, Size size, {
    double textScale = 1, bool series = false, bool autoPlay = false,
    Future<void>? until,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final messenger = t.binding.defaultBinaryMessenger;
    windowButtons = true;
    for (final name in ['idlix/window', 'fullscreen_window']) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'showButtons') windowButtons = call.arguments as bool;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    session = PlaybackSession(sources: PlaybackSources(
      resolve: (_, tick, _, _) async {
        countdown = tick;
        await until;
        return const ResolvedPlayback(hlsMasterUrl: 'http://127.0.0.1:9/a.m3u8');
      },
      findSubtitle: (_, _) async => null,
      seriesDetail: SeriesRepository().seriesDetail,
      episodeDetail: SeriesRepository().episodeDetail));
    final args = DetailArgs(
      contentType: series ? 'series' : 'movie', slug: 'show', autoPlay: autoPlay);
    final IdlixRepository site = series ? SeriesRepository() : FilmRepository();
    final c = DetailController(args, session: session, repository: site);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: w!),
      home: Builder(builder: (context) => TextButton(
        onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
          builder: (_) => DetailPage(args, controller: c))),
        child: const Text('home')))));
    await t.tap(find.text('home'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    return c;
  }

  /// On the picture of a phone, among the other buttons of a wide window.
  Finder playButton() => find.byTooltip(s.playNow).evaluate().isNotEmpty
      ? find.byTooltip(s.playNow)
      : find.byIcon(Icons.play_arrow).first;

  Future<void> play(WidgetTester t) async {
    await t.tap(playButton());
    await settle(t, 6);
    expect(session.error, isNull);
    expect(video.playing, isTrue);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  Rect player(WidgetTester t) => t.getRect(find.byType(MobilePlayerView));
  bool shown(WidgetTester t) => find.byType(PlayerTimeline).hitTestable().evaluate().isNotEmpty;

  for (final size in const [Size(1100, 760), Size(1920, 1000), Size(700, 600)]) {
    testWidgets('a wide picture, then the whole window, with back in the corner at $size', (t) async {
      await open(t, size);
      final picture = t.getRect(find.byType(NetImage).first);
      expect((picture.topLeft, picture.width), (Offset.zero, size.width));
      expect(t.getBottomLeft(find.text(s.myList)).dy, lessThanOrEqualTo(picture.bottom));
      expect(picture.bottom, lessThan(size.height));
      expect(t.getTopLeft(find.byTooltip(s.back)), const Offset(8, 8));
      expect(headStarts, ['movie f']);

      await play(t);
      expect(player(t), Offset.zero & size);
      expect(t.getTopLeft(find.byTooltip(s.back)), const Offset(8, 8));
      expect(t.getRect(find.byType(PlayerTimeline)).left, lessThanOrEqualTo(24));
      expect(find.text(s.myList), findsNothing);
      expect(t.takeException(), isNull);

      await t.tap(find.byTooltip(s.back));
      await settle(t, 2);
      expect(session.isIdle, isTrue);
      expect(find.text(s.myList), findsOneWidget);
      await t.tap(find.byTooltip(s.back));
      await t.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      await close(t);
    }, variant: _computer);
  }

  testWidgets('a title started from Home goes back to Home', (t) async {
    await open(t, const Size(1100, 760), autoPlay: true);
    await settle(t, 6);
    expect(video.playing, isTrue);
    expect(headStarts, isEmpty);
    await t.tap(find.byTooltip(s.back));
    await settle(t, 3);
    expect(find.text('home'), findsOneWidget);
    await close(t);
  }, variant: _computer);

  testWidgets('mouse: click, double click, and controls that come and go', (t) async {
    await open(t, const Size(1100, 760));
    await play(t);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(500, 300));
    addTearDown(mouse.removePointer);
    Future<void> click() async {
      await mouse.down(const Offset(500, 300));
      await mouse.up();
      await t.pump(const Duration(milliseconds: 50));
    }
    MouseCursor? cursor() => t.widgetList<MouseRegion>(find.descendant(
      of: find.byType(MobilePlayerView), matching: find.byType(MouseRegion))).first.cursor;

    await click();
    expect(video.playing, isFalse);
    await t.pump(const Duration(seconds: 1));
    await click();
    expect(video.playing, isTrue);
    await t.pump(const Duration(seconds: 1));
    await click();
    await click();
    expect(video.playing, isTrue);
    expect(find.byTooltip(s.exitFullscreen), findsOneWidget);

    await t.pump(Duration(milliseconds: PlayerSettingsStore.instance.autoHideDelayMs));
    await t.pump(const Duration(seconds: 1));
    expect((shown(t), cursor()), (false, SystemMouseCursors.none));
    await mouse.moveTo(const Offset(520, 320));
    await t.pump(const Duration(milliseconds: 300));
    expect((shown(t), cursor()), (true, MouseCursor.defer));

    await mouse.moveTo(t.getCenter(find.byType(PlayerTimeline)));
    await t.pump(const Duration(seconds: 20));
    expect(shown(t), isTrue);
    expect(find.text('00:20'), findsOneWidget);
    await close(t);
  }, variant: _computer);

  testWidgets('the buttons of a Mac window hide with the controls', (t) async {
    await open(t, const Size(1100, 760));
    await play(t);
    expect(windowButtons, isTrue);
    await t.pump(Duration(milliseconds: PlayerSettingsStore.instance.autoHideDelayMs));
    await t.pump(const Duration(seconds: 1));
    expect((shown(t), windowButtons), (false, false));
    session.stop();
    await settle(t, 2);
    expect(find.text(s.myList), findsOneWidget);
    expect(windowButtons, isTrue);
    await close(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('keyboard: pause, skip, volume, mute and full screen', (t) async {
    await open(t, const Size(1100, 760));
    await play(t);
    Future<void> press(LogicalKeyboardKey key) async {
      await t.sendKeyEvent(key);
      await settle(t);
    }
    await press(LogicalKeyboardKey.space);
    expect(video.playing, isFalse);
    await press(LogicalKeyboardKey.keyK);
    expect(video.playing, isTrue);
    await press(LogicalKeyboardKey.arrowRight);
    expect(video.log.last, 'seek 10');
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    expect(video.volume, closeTo(0.8, 0.001));
    await press(LogicalKeyboardKey.keyM);
    expect(video.volume, 0);
    await press(LogicalKeyboardKey.keyM);
    expect(video.volume, closeTo(0.8, 0.001));
    await press(LogicalKeyboardKey.keyF);
    expect(find.byTooltip(s.exitFullscreen), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    expect(find.byTooltip(s.fullscreen), findsOneWidget);
    expect(video.playing, isTrue);
    await close(t);
  }, variant: _computer);

  testWidgets('a paused video that is left alone says what is on', (t) async {
    await open(t, const Size(1100, 760));
    await play(t);
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(t);
    double opacity() => t.widget<AnimatedOpacity>(find.ancestor(
      of: find.text(s.youAreWatching), matching: find.byType(AnimatedOpacity))).opacity;
    expect(opacity(), 0);
    await t.pump(const Duration(seconds: 9));
    await t.pump(const Duration(seconds: 1));
    expect((opacity(), shown(t)), (1, false));
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(t);
    expect((opacity(), video.playing), (0, true));
    await close(t);
  }, variant: _computer);

  for (final (variant, size, scale) in [
    (_computer, const Size(1100, 760), 1.0), (_computer, const Size(700, 600), 1.0),
    (_computer, const Size(420, 600), 1.0),
    (_phone, const Size(360, 740), 1.0), (_phone, const Size(360, 740), 1.6),
    (_phone, const Size(820, 1180), 1.0), (_phone, const Size(1180, 820), 1.0),
  ]) {
    testWidgets('an episode shows every control at $size (text x$scale)', (t) async {
      video.length = const Duration(minutes: 20);
      await open(t, size, textScale: scale, series: true);
      await play(t);
      expect(t.takeException(), isNull);
      for (final name in [
        s.back, s.rewind10s, s.forward10s, s.nextEpisode, s.audioAndSubtitles, s.playerOptions,
        s.sendToTv, s.jumpToTime, s.mute, s.fullscreen,
      ]) {
        expect(
          find.byTooltip(name).hitTestable().evaluate().length +
              find.widgetWithText(TextButton, name).hitTestable().evaluate().length,
          1, reason: name);
      }
      expect(find.text('20:00'), findsOneWidget);

      video.at = const Duration(minutes: 19, seconds: 30);
      await settle(t, 4);
      expect(find.text(s.nextEpisodeIn(30)).hitTestable(), findsOneWidget);
      expect(headStarts, ['episode s1e1', 'episode s1e2']);
      expect(t.takeException(), isNull);
      await t.tap(find.text(s.nextEpisodeIn(30)));
      await settle(t, 3);
      expect(session.target?.contentId, 's1e2');
      await close(t);
    }, variant: variant);
  }

  for (final scale in [1.0, 1.6]) {
    testWidgets('a phone: 16:9 above the details, and names in full screen (text x$scale)',
      (t) async {
        await open(t, const Size(360, 740), textScale: scale, series: true);
        await play(t);
        expect(player(t), Offset.zero & const Size(360, 202.5));
        await t.tap(find.byTooltip(s.fullscreen));
        t.view.physicalSize = const Size(740, 360);
        await settle(t, 2);
        expect(player(t).size, const Size(740, 360));
        expect(find.text(s.lock).hitTestable(), findsOneWidget);
        expect(find.text(s.episodes).hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip(s.back));
        t.view.physicalSize = const Size(360, 740);
        await settle(t, 2);
        expect((session.isIdle, video.playing), (false, true));
        expect(player(t).width, 360);
        await close(t);
      }, variant: _phone);
  }

  testWidgets('the start screen counts down with the title', (t) async {
    final gate = Future<void>.delayed(const Duration(seconds: 4));
    await open(t, const Size(1100, 760), until: gate);
    await t.tap(playButton());
    await t.pump();
    countdown!(3);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final start = find.byType(StartingView);
    expect(find.descendant(of: start, matching: find.text('Film')), findsOneWidget);
    expect(find.text(s.startingInSeconds(3)), findsOneWidget);
    double? ring() =>
        t.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value;
    expect(ring(), closeTo(1 / 3, 0.01));
    countdown!(0);
    await t.pump();
    expect((ring(), find.text(s.loadingSecureStream).evaluate().length), (null, 1));
    await t.tap(find.byTooltip(s.back));
    await t.pump(const Duration(seconds: 4));
    expect(session.isIdle, isTrue);
    await close(t);
  }, variant: _computer);

  testWidgets('panels open above the buttons for a mouse', (t) async {
    await open(t, const Size(1100, 760));
    await play(t);
    await t.tap(find.byTooltip(s.playbackSpeed));
    await t.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byType(BottomSheet), findsNothing);
    final panel = t.getRect(find.text(s.playbackSpeedCustom));
    expect(panel.left, greaterThan(1100 / 2));
    expect(panel.bottom, lessThan(t.getTopLeft(find.byType(PlayerTimeline)).dy));
    await t.pump(const Duration(seconds: 20));
    expect(t.widget<AnimatedOpacity>(find.ancestor(
      of: find.byType(PlayerTimeline), matching: find.byType(AnimatedOpacity))).opacity, 1);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text(s.playbackSpeedCustom), findsNothing);
    expect(video.playing, isTrue);
    await close(t);
  }, variant: _computer);
}
