import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/config.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/models/player_appearance.dart';
import 'package:idlix/core/models/subdl.dart';
import 'package:idlix/core/repository/idlix_repository.dart';
import 'package:idlix/core/repository/subdl_repository.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/core/store/player_appearance_store.dart';
import 'package:idlix/core/store/player_settings_store.dart';
import 'package:idlix/core/store/prefs.dart';
import 'package:idlix/core/models/watch_history_item.dart';
import 'package:idlix/core/store/watch_history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    await Prefs.instance.clear();
  });

  test('player settings: defaults, snapping and persistence', () {
    final s = PlayerSettingsStore.instance..load();
    expect(
      (s.playbackSpeed, s.qualityHeight, s.audioLanguage, s.autoHideDelayMs, s.doubleTapIntervalSec),
      (1.0, 0, null, 5000, 10),
    );
    expect(s.volumeBoost, 100);
    expect(s.backgroundPlayEnabled && s.pipButtonEnabled && s.matchRefreshRate, isTrue);
    s
      ..setPlaybackSpeed(9)
      ..setQualityHeight(720)
      ..setAudioLanguage('en')
      ..setAutoHideDelayMs(99999)
      ..setDoubleTapIntervalSec(20)
      ..setVolumeBoost(999)
      ..setBackgroundPlayEnabled(false)
      ..load();
    expect(
      (s.playbackSpeed, s.qualityHeight, s.audioLanguage, s.autoHideDelayMs, s.doubleTapIntervalSec),
      (5.0, 720, 'en', 8000, 15),
    );
    expect((s.backgroundPlayEnabled, s.volumeBoost), (false, 200));
    s
      ..setQualityHeight(-1080)
      ..setAudioLanguage('  ')
      ..setAutoHideDelayMs(4000);
    expect((s.qualityHeight, s.audioLanguage, s.autoHideDelayMs), (0, null, 3000));
  });

  test('appearance survives a restart and resets', () {
    final s = PlayerAppearanceStore.instance..load();
    s
      ..update((a) => a.copyWith(
        backgroundColor: 0xFF0B192C, size: SubtitleSize.small, posX: .32, posY: .01))
      ..addRecentColor(0xFF112233)
      ..load();
    expect(s.value.backgroundColor, 0xFF0B192C);
    expect((s.value.size, s.value.posX, s.value.posY), (SubtitleSize.small, .32, .08));
    expect(s.recentColors.value, [0xFF112233]);
    s.resetPosition();
    expect((s.value.posX, s.value.posY), (.5, .92));
    expect(s.value.backgroundColor, 0xFF0B192C);
    s
      ..resetAll()
      ..load();
    expect(s.value.backgroundColor, PlayerAppearance.defaultBackground);
  });

  test('a title is finished in its last minute, as on the website', () {
    WatchHistoryItem at(int seconds, int of) => WatchHistoryItem(
      contentId: 'a', title: 'A', positionMs: seconds * 1000, durationMs: of * 1000);
    expect([for (final s in [29, 30, 6530, 6539, 6540, 6600]) at(s, 6600).isUnfinished],
      [false, true, true, true, false, false]);
    expect([for (final s in [269, 270]) at(s, 300).isUnfinished], [true, false],
      reason: 'the last tenth of a short video');
    expect(at(60, 0).isUnfinished, isTrue, reason: 'length not known yet');
  });

  test('watch history keeps progress, order and starts finished titles over', () {
    final s = WatchHistoryStore.instance..load();
    s
      ..recordStart(contentId: 'a', contentType: 'movie', title: 'A', posterUrl: '/a.jpg')
      ..recordStart(contentId: 'b', contentType: 'movie', title: 'B')
      ..updateProgress('a', 50000, 100000)
      ..updateProgress('missing', 1, 2)
      ..recordStart(contentId: 'a', contentType: 'movie', title: 'A')
      ..load();
    expect(s.value.map((i) => i.contentId), ['a', 'b']);
    expect(s.value.first.posterUrl, '/a.jpg');
    expect(s.savedPosition('a'), 50000);
    s.updateProgress('a', 96000, 100000);
    expect(s.savedPosition('a'), 0);
    for (var i = 0; i < 70; i++) {
      s.recordStart(contentId: '$i', contentType: 'movie', title: '$i');
    }
    expect(s.value, hasLength(60));
  });

  test('signed-in user is cached', () {
    final s = AuthSessionStore.instance
      ..setAuthenticated(const IdlixUser(id: 'u1', username: 'tester', displayName: 'Tester'));
    s.value = null;
    s.load();
    expect(s.value?.effectiveName, 'Tester');
    s
      ..setGuest()
      ..load();
    expect(s.isAuthenticated, isFalse);
  });

  test('SubDL never exposes the built-in key', () {
    final r = SubdlRepository.instance;
    expect((r.usesDefaultKey, r.customApiKey), (true, ''));
    r.setConfig(useDefault: false, customKey: '  user_key ');
    expect((r.usesDefaultKey, r.customApiKey), (false, 'user_key'));
    r.setConfig(useDefault: true);
    expect((r.usesDefaultKey, r.customApiKey), (true, 'user_key'));
    r.setConfig(useDefault: false, customKey: AppConfig.subdlDefaultApiKey);
    expect((r.usesDefaultKey, r.customApiKey), (true, ''));
  });

  test('SubDL search parameters and results', () {
    final movie = SubdlRepository.buildSearchUri(
      const SubdlQuery(filmName: 'Avatar', year: 2009), 'k').queryParameters;
    expect(movie, {
      'api_key': 'k', 'languages': 'ID,EN', 'film_name': 'Avatar', 'year': '2009', 'type': 'movie',
    });
    final tv = SubdlRepository.buildSearchUri(
      const SubdlQuery(sdId: 12345, filmName: 'x', type: 'tv', season: 2, episode: 4), 'k',
    ).queryParameters;
    expect(tv['sd_id'], '12345');
    expect(tv['film_name'], isNull);
    expect((tv['season_number'], tv['episode_number']), ('2', '4'));
    expect(
      SubdlRepository.parseResult({'status': false, 'error': 'daily limit'}),
      isA<SubdlFailure>().having((f) => f.reason, 'reason', SubdlErrorReason.quota),
    );
    expect(SubdlRepository.parseResult({'status': true}), isA<SubdlNotFound>());
  });

  test('redeem candidates prefer the /api path', () {
    const o = 'https://z4.idlixku.com';
    for (final url in ['/watch/session/redeem', '/api/watch/session/redeem', '']) {
      expect(IdlixRepository.redeemCandidates(url, o).first, '$o/api/watch/session/redeem');
    }
  });
}
