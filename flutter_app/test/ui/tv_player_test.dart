import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:idlix/core/hls/hls_proxy.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/models/subdl.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/tv/tv_player_page.dart';
import 'package:idlix/tv/tv_subtitle_panel.dart';
import 'package:idlix/tv/tv_widgets.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../support.dart';

/// A video whose seeks take a moment, as real ones do.
class _FakeVideo extends VideoPlayerPlatform {
  // One per opened video; the engine opens a new one for each episode.
  StreamController<VideoEvent> events = StreamController<VideoEvent>();
  int opened = 0;
  Duration length = const Duration(seconds: 40);
  Duration at = Duration.zero;
  bool playing = false;
  final log = <String>[];

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    events = StreamController<VideoEvent>();
    at = Duration.zero;
    playing = false;
    opened++;
    events.add(VideoEvent(
      eventType: VideoEventType.initialized,
      duration: length, size: const Size(640, 360)));
    return opened;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;
  @override
  Future<void> seekTo(int playerId, Duration position) async {
    // Real players report buffering while the seek is still under way.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    events.add(VideoEvent(eventType: VideoEventType.bufferingStart));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    events.add(VideoEvent(eventType: VideoEventType.bufferingEnd));
    log.add('seek ${position.inSeconds}');
    at = position;
  }

  @override
  Future<void> play(int playerId) async {
    log.add('play');
    playing = true;
  }

  @override
  Future<void> pause(int playerId) async => playing = false;
  @override
  Future<Duration> getPosition(int playerId) async => at;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool allow) async {}
  @override
  Future<void> setMixWithOthers(bool mix) async {}
  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(int id, bool prevents) async {}
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox.expand();
}

void main() {
  late _FakeVideo video;

  // Started here so that its timers belong to no test's fake clock.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    (await HlsProxy.instance.openSession('http://127.0.0.1:9/x.m3u8')).close();
  });

  setUp(() async {
    await resetStores();
    VideoPlayerPlatform.instance = video = _FakeVideo();
  });

  Future<void> settle(WidgetTester t, [int ms = 300]) async {
    // Real time for the loopback proxy, fake time for timers and animations.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await t.pump();
    await t.pump(Duration(milliseconds: ms));
    await t.pump();
  }

  Future<void> press(WidgetTester t, LogicalKeyboardKey k, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await t.sendKeyEvent(k);
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  String? button() => FocusManager.instance.primaryFocus?.context
      ?.findAncestorWidgetOfExactType<TvButton>()?.label;

  Future<PlaybackSession> open(WidgetTester t, [
    PlaybackTarget target = const PlaybackTarget(
      contentId: 'm', contentType: 'movie', title: 'Film'),
  ]) async {
    t.view.physicalSize = const Size(960, 540);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = PlaybackSession(sources: PlaybackSources(
      resolve: (_, _, _, _) async => const ResolvedPlayback(
        hlsMasterUrl: 'http://127.0.0.1:9/master.m3u8',
        subtitles: [
          SubtitleTrack(lang: 'en', label: 'English', path: 'http://127.0.0.1:9/en.vtt'),
          SubtitleTrack(lang: 'id', label: 'Indonesia', path: 'http://127.0.0.1:9/id.vtt'),
        ]),
      seriesDetail: (_) async => const SeriesDetail(
        title: 'Show', slug: 'show', seasons: [Season(seasonNumber: 1)],
        defaultSeason: Season(seasonNumber: 1, episodes: [
          Episode(id: 'e1', episodeNumber: 1, name: 'One'),
          Episode(id: 'e2', episodeNumber: 2, name: 'Two'),
        ])),
      searchSubdl: (_) async => const SubdlNotFound()));
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(tv: true),
      home: Builder(builder: (c) => TextButton(
        onPressed: () => Navigator.push(c, MaterialPageRoute<void>(
          builder: (_) => TvPlayerPage(target, session: session))),
        child: const Text('home')))));
    await t.tap(find.text('home'));
    for (var i = 0; i < 6; i++) {
      await settle(t);
    }
    expect(session.error, isNull);
    expect(video.playing, isTrue);
    return session;
  }

  testWidgets('scrubbing back after the end jumps there instead of restarting', (t) async {
    await open(t);
    expect(button(), 'Pause');
    video.at = const Duration(seconds: 40);
    video.events.add(VideoEvent(eventType: VideoEventType.completed));
    await settle(t, 600);
    video.log.clear();
    await press(t, LogicalKeyboardKey.arrowUp);
    await press(t, LogicalKeyboardKey.arrowLeft, 2);
    expect(find.text('SEEK MODE'), findsOneWidget);
    await press(t, LogicalKeyboardKey.select);
    await settle(t, 600);
    expect(video.log.first, 'seek 20');
    expect(video.log, isNot(contains('seek 0')));
    expect(video.log, contains('play'));
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('subtitle panel opens from the controls, selects and returns', (t) async {
    final session = await open(t);
    final seen = <String?>[];
    for (var i = 0; i < 4; i++) {
      await press(t, LogicalKeyboardKey.arrowRight);
      seen.add(button());
    }
    expect(seen, ['-10s', '+10s', 'Sub: English', '1.00x']);
    await press(t, LogicalKeyboardKey.arrowLeft);
    await press(t, LogicalKeyboardKey.select);
    await settle(t);
    expect(find.byType(TvSubtitlePanel), findsOneWidget);
    // Off, English, Indonesia.
    await press(t, LogicalKeyboardKey.arrowDown, 2);
    await press(t, LogicalKeyboardKey.select);
    await settle(t);
    expect(session.activeSubtitle?.lang, 'id');
    expect(find.byType(TvSubtitlePanel), findsNothing);
    expect(button(), 'Pause', reason: 'focus comes back to the controls');
    expect(t.takeException(), isNull);
  });

  testWidgets('seek bar is reachable after the controls were hidden', (t) async {
    await open(t);
    await t.pump(const Duration(seconds: 7));
    expect(find.byType(TvButton), findsNothing);
    await press(t, LogicalKeyboardKey.arrowUp);
    expect(button(), 'Pause');
    await press(t, LogicalKeyboardKey.arrowUp);
    await press(t, LogicalKeyboardKey.arrowRight);
    expect(find.text('SEEK MODE'), findsOneWidget);
  });

  testWidgets('controls hide by themselves; back hides them, then leaves', (t) async {
    await open(t);
    await t.pump(const Duration(seconds: 7));
    expect(find.byType(TvButton), findsNothing);
    await press(t, LogicalKeyboardKey.arrowRight);
    await settle(t);
    expect(video.log.last, startsWith('seek 10'));
    expect(find.byType(TvButton), findsWidgets);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(TvButton), findsNothing);
    expect(find.byType(TvPlayerPage), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t, 600);
    expect(find.byType(TvPlayerPage), findsNothing);
  });

  const episode = PlaybackTarget(
    contentId: 'e1', contentType: 'episode', title: 'Show E1', slug: 'show',
    season: 1, episode: 1);

  // Within the card's 90 s lead time from the start, so it shows at once.
  testWidgets('next episode card takes the focus and plays the next one', (t) async {
    video.length = const Duration(seconds: 80);
    final session = await open(t, episode);
    expect(button(), S.current.playNextEpisode);
    await press(t, LogicalKeyboardKey.select);
    for (var i = 0; i < 6; i++) {
      await settle(t);
    }
    expect(session.target?.contentId, 'e2');
    expect(session.error, isNull);
    expect((video.opened, video.playing), (2, true));
    expect(session.next, isNull);
    expect(find.text(S.current.playNextEpisode), findsNothing);
  });

  testWidgets('scrubbing back after the end does not skip to the next episode', (t) async {
    video.length = const Duration(seconds: 80);
    final session = await open(t, episode);
    await t.binding.handlePopRoute();
    await settle(t);
    video.at = const Duration(seconds: 80);
    video.events.add(VideoEvent(eventType: VideoEventType.completed));
    await settle(t, 600);
    await press(t, LogicalKeyboardKey.arrowUp);
    await press(t, LogicalKeyboardKey.arrowUp);
    await press(t, LogicalKeyboardKey.arrowLeft, 2);
    await press(t, LogicalKeyboardKey.select);
    await settle(t, 600);
    expect(session.target?.contentId, 'e1');
    expect((video.opened, video.playing), (1, true));
    expect(video.log, isNot(contains('seek 0')));
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('dismissing the card returns to the player', (t) async {
    video.length = const Duration(seconds: 80);
    final session = await open(t, episode);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(TvPlayerPage), findsOneWidget);
    expect((session.nextDismissed, session.target?.contentId), (true, 'e1'));
    await press(t, LogicalKeyboardKey.select);
    await settle(t);
    expect(button(), 'Pause');
  });
}
