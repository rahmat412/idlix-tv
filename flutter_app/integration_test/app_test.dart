import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/config.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/net/api_client.dart';
import 'package:idlix/core/repository/watch_history_sync.dart';
import 'package:idlix/core/repository/watch_progress_api.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/platform/desktop_web_view.dart';
import 'package:idlix/playback/playback_session.dart';
import 'package:idlix/playback/player_engine.dart';
import 'package:idlix/playback/volume_boost.dart';
import 'package:idlix/ui/app_colors.dart';
import 'package:idlix/ui/verification_overlay.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../test/fake_progress_api.dart';

/// What only a real device can show: that this platform's video player and web
/// view work with the app. Run with `flutter test integration_test -d <device>`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Its own storage, so that a test never touches what the app on this device has saved.
    SharedPreferences.setPrefix('integration_test.');
    await Prefs.init();
    await ApiClient.instance.init(userAgent: 'IDLIX test');
    await prepareWindowsWebView(AppConfig.backendUri.host, ApiClient.instance.dns.lookup);
  });

  const target = PlaybackTarget(contentId: 'test', contentType: 'movie', title: 'Test');

  Future<void> until(WidgetTester t, bool Function() done, String what, [int seconds = 60]) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed.inSeconds > seconds) fail('Timed out: $what');
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('plays, skips and pauses a stream, and tells the account', (t) async {
    final account = FakeProgressApi()
      ..positions['test'] = const ServerProgress(progressSec: 60, durationSec: 634);
    final sync = WatchHistorySync.instance = WatchHistorySync(api: account)..start();
    AuthSessionStore.instance.setAuthenticated(const IdlixUser(id: 'test'));
    addTearDown(() {
      AuthSessionStore.instance.setGuest();
      sync.dispose();
    });
    final session = PlaybackSession(sources: PlaybackSources(
      resolve: (_, _, _, _) async => const ResolvedPlayback(
        hlsMasterUrl: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
        progressToken: 'token', playbackSessionId: 'session')));
    final engine = PlayerEngine(session);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(tv: false),
      home: ListenableBuilder(
        listenable: engine,
        builder: (_, _) => engine.controller == null
            ? const SizedBox()
            : VideoPlayer(engine.controller!))));
    await session.play(target);
    void healthy() => expect(session.error, isNull);

    await until(t, () => engine.position.value > 63000 || session.error != null, 'playing');
    healthy();
    expect(account.sent.first['progress'], inInclusiveRange(58, 64));
    expect(engine.durationMs, greaterThan(600000));
    expect(engine.controller!.value.size.width, greaterThan(0));
    expect(engine.qualities, isNotEmpty);

    if (VolumeBoost.supported) {
      final before = engine.position.value;
      await engine.setVolumeBoost(200);
      expect(engine.boostFailed, isFalse);
      await until(t, () => engine.position.value > before + 2000 || session.error != null,
        'going on with the sound boosted');
      healthy();
      expect(engine.position.value, lessThan(before + 20000));
    }

    await engine.seekTo(300000);
    await until(t, () => engine.position.value > 301000 || session.error != null, 'skipping');
    healthy();
    await engine.pause();
    await until(t, () => !engine.isPlaying, 'pausing');
    await until(t, () => (account.sent.last['progress'] as int) >= 300, 'saving the position');
    expect(account.sent.last['watchedSeconds'], inInclusiveRange(1, 30));

    await t.pumpWidget(const SizedBox());
    engine.dispose();
    session.dispose();
  });

  testWidgets('the security check answers', (t) async {
    // Cloudflare's public test key, which always passes.
    final session = PlaybackSession(sources: PlaybackSources(
      resolve: (_, _, verify, _) async => ResolvedPlayback(
        hlsMasterUrl: await verify(VerificationChallenge(
          siteKey: '1x00000000000000000000AA', action: 'play',
          originUrl: '${AppConfig.origin}/')) ?? '')));
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(tv: false),
      home: ListenableBuilder(
        listenable: session,
        builder: (_, _) =>
            session.challenge == null ? const SizedBox() : VerificationOverlay(session))));
    final playing = session.play(target);
    await until(t, () => session.stream != null || session.error != null, 'the check');
    await playing;
    expect(session.error, isNull);
    expect(session.stream!.hlsMasterUrl, contains('DUMMY'));
    await t.pumpWidget(const SizedBox());
    session.dispose();
  });
}
