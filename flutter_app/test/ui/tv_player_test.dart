import 'package:filter_player/filter_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:idlix/core/hls/hls_proxy.dart';
import 'package:idlix/core/models/catalog.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/models/subdl.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/repository/watch_history_sync.dart';
import 'package:idlix/core/repository/watch_progress_api.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/playback/volume_boost.dart';
import 'package:idlix/tv/tv_episode_panel.dart';
import 'package:idlix/tv/tv_player_page.dart';
import 'package:idlix/tv/tv_subtitle_panel.dart';
import 'package:idlix/tv/tv_widgets.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../fake_progress_api.dart';
import '../support.dart';
import 'fake_video.dart';

void main() {
  late FakeVideo video;
  var resolved = 0;

  // Started here so that its timers belong to no test's fake clock.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    (await HlsProxy.instance.openSession('http://127.0.0.1:9/x.m3u8')).close();
  });

  setUp(() async {
    resolved = 0;
    await resetStores();
    VideoPlayerPlatform.instance = video = FakeVideo();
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
    List<Season> seasons = const [Season(seasonNumber: 1)],
  ]) async {
    t.view.physicalSize = const Size(960, 540);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = PlaybackSession(sources: PlaybackSources(
      resolve: (_, _, _, _) async => ResolvedPlayback(
        hlsMasterUrl: 'http://127.0.0.1:9/master.m3u8?t=${++resolved}',
        progressToken: 'token', playbackSessionId: 'session',
        subtitles: const [
          SubtitleTrack(lang: 'en', label: 'English', path: 'http://127.0.0.1:9/en.vtt'),
          SubtitleTrack(lang: 'id', label: 'Indonesia', path: 'http://127.0.0.1:9/id.vtt'),
        ]),
      episodeDetail: (_, season, _) async => EpisodeResponse(
        season: Season(seasonNumber: season, episodes: [
          for (var n = 1; n <= 30; n++)
            Episode(id: 's${season}e$n', episodeNumber: n, name: 'Part $n'),
        ])),
      seriesDetail: (_) async => SeriesDetail(
        title: 'Show', slug: 'show', seasons: seasons,
        defaultSeason: const Season(seasonNumber: 1, episodes: [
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

  group('an address lasts an hour', () {
    late DateTime clock;
    setUp(() {
      clock = DateTime(2026);
      PlaybackSession.now = () => clock;
      video.length = const Duration(minutes: 105);
    });
    tearDown(() => PlaybackSession.now = DateTime.now);

    Future<void> watch(WidgetTester t, Duration d) async {
      clock = clock.add(d);
      video.at += d;
      await settle(t, 600);
      await settle(t, 600);
    }

    testWidgets('it is replaced before that, while the video goes on', (t) async {
      final session = await open(t);
      await watch(t, const Duration(minutes: 49));
      expect(resolved, 1);
      await watch(t, const Duration(minutes: 2));
      expect((resolved, video.opened, video.playing), (2, 1, true));
      expect(session.stream?.hlsMasterUrl, endsWith('t=2'));
      await watch(t, const Duration(minutes: 5));
      expect(resolved, 2);
      // The rest fits in the new hour.
      await watch(t, const Duration(minutes: 46));
      expect(resolved, 2);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('after a longer pause playback starts again where it was', (t) async {
      final session = await open(t);
      await watch(t, const Duration(minutes: 30));
      clock = clock.add(const Duration(hours: 3));
      video.log.clear();
      video.events.addError(PlatformException(code: 'VideoError', message: '403'));
      for (var i = 0; i < 6; i++) {
        await settle(t);
      }
      expect((session.error, resolved, video.opened, video.playing), (null, 2, 2, true));
      expect(video.log.first, 'seek 1800');
      // A fresh address that fails is a real problem and is shown.
      video.events.addError(PlatformException(code: 'VideoError', message: 'broken'));
      await settle(t);
      expect((session.error != null, resolved), (true, 2));
      await t.pump(const Duration(seconds: 5));
    });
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

  group('volume boost', () {
    late FakeFilterPlayer filters;
    void hasPlayer({required bool isDefault}) =>
        FilterPlayer.instance = filters = FakeFilterPlayer(isDefault: isDefault);
    tearDown(() => FilterPlayer.instance = null);

    Future<void> choose(WidgetTester t, String from, String to, int steps) async {
      await press(t, LogicalKeyboardKey.arrowRight, 5);
      expect(button(), from);
      await press(t, LogicalKeyboardKey.select);
      await settle(t);
      await press(t, steps > 0 ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowUp,
        steps.abs());
      expect(button(), to);
      await press(t, LogicalKeyboardKey.select);
      await settle(t);
      await settle(t);
    }

    testWidgets('changes the sound at once and stays for the next video', (t) async {
      hasPlayer(isDefault: true);
      final session = await open(t);
      await choose(t, '100%', '200%', 2);
      expect((filters.graph, video.opened), (VolumeBoost.filter(200), 1));
      expect(button(), 'Pause', reason: 'the panel closed');

      await session.retry();
      await settle(t);
      await settle(t);
      expect((filters.graph, video.opened), (VolumeBoost.filter(200), 2));
      expect(t.takeException(), isNull);
    });

    testWidgets('changes player where needed, at the same place in the video', (t) async {
      hasPlayer(isDefault: false);
      await open(t);
      expect(filters.used, isFalse);
      video.at = const Duration(seconds: 20);
      await t.pump(const Duration(seconds: 1));
      await choose(t, '100%', '200%', 2);
      expect((filters.used, filters.graph), (true, VolumeBoost.filter(200)));
      expect((video.opened, video.at.inSeconds, video.playing), (2, 20, true));

      await choose(t, '200%', '300%', 1);
      expect((filters.graph, video.opened), (VolumeBoost.filter(300), 2));

      await choose(t, '300%', 'Normal', -3);
      expect((filters.used, filters.graph, video.opened), (false, '', 3));
      expect(video.at.inSeconds, 20);
      expect(t.takeException(), isNull);
    });

    testWidgets('a refusal is explained and the video plays on', (t) async {
      hasPlayer(isDefault: true);
      await open(t);
      filters.refuses = true;
      await choose(t, '100%', '200%', 2);
      expect(find.text(S.current.volumeBoostFailed), findsOneWidget);
      expect(video.playing, isTrue);
      expect(t.takeException(), isNull);
    });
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

  group('episode list', () {
    const seasons = [Season(seasonNumber: 1), Season(seasonNumber: 2)];

    String? row() => (FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<EpisodeRow>())?.episode.id;

    Future<void> openList(WidgetTester t) async {
      await press(t, LogicalKeyboardKey.arrowRight, 4);
      expect(button(), S.current.episodes);
      await press(t, LogicalKeyboardKey.select);
      await settle(t);
    }

    testWidgets('starts at this episode and plays one of another season', (t) async {
      final session = await open(t, episode, seasons);
      await openList(t);
      expect(row(), 'e1');
      await press(t, LogicalKeyboardKey.arrowUp);
      expect(button(), 'Season 1');
      await press(t, LogicalKeyboardKey.arrowRight);
      await press(t, LogicalKeyboardKey.select);
      await settle(t);
      expect(button(), 'Season 2');
      await press(t, LogicalKeyboardKey.arrowDown, 2);
      expect(row(), 's2e2');
      await press(t, LogicalKeyboardKey.select);
      for (var i = 0; i < 6; i++) {
        await settle(t);
      }
      expect((session.target?.contentId, session.error), ('s2e2', null));
      expect((video.opened, video.playing), (2, true));
      expect(find.byType(TvEpisodePanel), findsNothing);
      expect(button(), 'Pause');
    });

    testWidgets('opens far down a long season', (t) async {
      await open(t, const PlaybackTarget(
        contentId: 's2e25', contentType: 'episode', title: 'Show', slug: 'show',
        season: 2, episode: 25), seasons);
      await openList(t);
      expect(row(), 's2e25');
      await press(t, LogicalKeyboardKey.arrowUp);
      expect(row(), 's2e24');
      for (var i = 0; i < 24; i++) {
        await press(t, LogicalKeyboardKey.arrowUp);
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(button(), 'Season 2');
    });

    testWidgets('quick presses never leave the list halfway', (t) async {
      await open(t, const PlaybackTarget(
        contentId: 's2e25', contentType: 'episode', title: 'Show', slug: 'show',
        season: 2, episode: 25), seasons);
      await openList(t);
      for (var i = 0; i < 100 && row() != 's2e1'; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await t.pump(const Duration(milliseconds: 16));
        expect(row(), isNotNull);
      }
      expect(row(), 's2e1');
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pump();
      expect(button(), 'Season 2');
    });

    testWidgets('back and this episode return to the video', (t) async {
      final session = await open(t, episode, seasons);
      await openList(t);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(TvEpisodePanel), findsNothing);
      expect(button(), 'Pause');
      await openList(t);
      await press(t, LogicalKeyboardKey.select);
      await settle(t);
      expect(find.byType(TvEpisodePanel), findsNothing);
      expect((video.opened, session.target?.contentId), (1, 'e1'));
    });

    testWidgets('films do not offer it', (t) async {
      await open(t);
      expect(find.text(S.current.episodes), findsNothing);
    });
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

  testWidgets('continues where the account stopped, and tells it where this ends', (t) async {
    final api = FakeProgressApi()
      ..positions['m'] = const ServerProgress(progressSec: 32, durationSec: 40);
    final sync = WatchHistorySync.instance = WatchHistorySync(api: api)..start();
    AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'u'));
    addTearDown(() {
      AuthSessionStore.instance.setGuest();
      sync.dispose();
      WatchHistorySync.instance = WatchHistorySync();
    });
    final session = await open(t);
    await settle(t, 600);
    expect(session.startPositionMs, 32000);
    expect(video.log, contains('seek 32'));
    expect(api.sent.first['progress'], 32);
    video.at = const Duration(seconds: 36);
    await settle(t, 600);
    await t.pumpWidget(const SizedBox());
    await settle(t);
    expect(api.sent.last['progress'], 36);
    expect(WatchHistoryStore.instance.find('m')?.synced, isTrue);
  });
}
