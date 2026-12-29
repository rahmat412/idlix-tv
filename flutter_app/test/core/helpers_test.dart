import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/player/player_helpers.dart';
import 'package:idlix/core/update/release_ini.dart';
import 'package:idlix/core/util/color_math.dart';
import 'package:idlix/core/util/subdl_title_cleaner.dart';

void main() {
  test('formatClock', () {
    expect(formatClock(0), '00:00');
    expect(formatClock(90000), '01:30');
    expect(formatClock(3723000), '1:02:03');
  });

  test('JumpToTime accepts mm:ss and h:mm:ss inside the video', () {
    expect(JumpToTime.parse('01:30', 600000), 90000);
    expect(JumpToTime.parse(' 1:02:03 ', 7200000), 3723000);
    expect(JumpToTime.parse('10:00', 600000), 600000);
    for (final bad in ['', '90', '1:60', '61:00', '-1:00', 'a:b', '1:2:3:4', '10:01']) {
      expect(JumpToTime.parse(bad, 600000), isNull, reason: bad);
    }
    expect(JumpToTime.parse('0:01', 0), isNull);
  });

  test('PlaybackSpeed clamps, parses and formats', () {
    for (final (i, o) in [(0.5, 0.5), (0.1, 0.25), (-1.0, 0.25), (10.0, 5.0), (double.nan, 1.0), (double.infinity, 1.0)]) {
      expect(PlaybackSpeed.clamp(i), o);
    }
    expect(PlaybackSpeed.presets, [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]);
    expect(PlaybackSpeed.parseCustom(' 1,5 '), 1.5);
    expect(PlaybackSpeed.parseCustom('9'), 5.0);
    for (final bad in ['', '  ', 'fast', '1.5x', 'NaN']) {
      expect(PlaybackSpeed.parseCustom(bad), isNull, reason: bad);
    }
    expect(PlaybackSpeed.format(1), '1.00x');
    expect(PlaybackSpeed.format(1.25), '1.25x');
  });

  test('RefreshRate picks the closest rate within 2 fps', () {
    expect(RefreshRate.choose(23.976, [24, 30, 60]), 24);
    expect(RefreshRate.choose(29.97, [24, 30, 60]), 30);
    expect(RefreshRate.choose(23.976, []), isNull);
    expect(RefreshRate.choose(0, [24, 60]), isNull);
    expect(RefreshRate.choose(120, [24, 30, 60]), isNull);
  });

  test('UpNextQueue', () {
    expect(UpNextQueue.order(2, 6), [3, 4, 5]);
    for (final (i, n) in [(5, 6), (0, 1), (-1, 6), (6, 6), (0, 0)]) {
      expect(UpNextQueue.order(i, n), isEmpty);
    }
    final shuffled = UpNextQueue.order(2, 6, shuffle: true, seed: 42);
    expect([...shuffled]..sort(), [3, 4, 5]);
    expect(UpNextQueue.order(2, 6, shuffle: true, seed: 42), shuffled);
    expect(UpNextQueue.nextIndex(2, 6), 3);
    expect(UpNextQueue.nextIndex(5, 6), isNull);
    expect(UpNextQueue.label(1, 14, 'The Final Step'), 'S1E14 — The Final Step');
  });

  test('VideoInfo formats every field', () {
    final d = VideoInfo.build(
      width: 1280, height: 720, codec: 'avc1', bitrateBps: 2500000, frameRateFps: 23.976,
      audioCodec: 'aac', audioLanguage: 'id', durationMs: 1500000,
    );
    expect(d.resolution, '1280 × 720');
    expect(d.codec, 'avc1');
    expect(d.bitrate, '2.5 Mbps');
    expect(d.frameRate, '24 fps');
    expect(d.audio, 'aac (id)');
    expect(d.duration, '25:00');
    final e = VideoInfo.build();
    expect({e.resolution, e.codec, e.bitrate, e.frameRate, e.audio, e.duration}, {'—'});
    expect(VideoInfo.formatBitrate(800000), '800 kbps');
    expect(VideoInfo.formatAudio(null, 'en'), 'en');
  });

  test('ColorMath round trips', () {
    expect(ColorMath.hsvToArgb(0, 0, 0), 0xFF000000);
    expect(ColorMath.hsvToArgb(0, 0, 1), 0xFFFFFFFF);
    final green = ColorMath.argbToHsv(ColorMath.hsvToArgb(120, 1, 1));
    expect(green.h, closeTo(120, 1));
    expect(green.s, closeTo(1, .01));
    expect(ColorMath.toHex(0xFFFF5722), '#FF5722');
    expect(ColorMath.toHex(0xFFFF5722, includeAlpha: true), '#FFFF5722');
    expect(ColorMath.parseHex('#FF5722'), 0xFFFF5722);
    expect(ColorMath.parseHex('#80FF5722'), 0x80FF5722);
    expect(ColorMath.parseHex('invalid'), isNull);
    expect(ColorMath.parseHex('#12'), isNull);
    expect(ColorMath.withAlpha(0xFF000000, .5) >> 24, 128);
  });

  test('SubdlTitleCleaner strips years, seasons and tags', () {
    for (final (raw, title, year) in [
      ('Avatar: The Way of Water (2022)', 'Avatar: The Way of Water', 2022),
      ('Loki Season 2 (2023) Sub Indo', 'Loki', 2023),
      ('Breaking Bad S01E02 [1080p]', 'Breaking Bad', null),
      ('Interstellar 2014', 'Interstellar', 2014),
      ('Game of Thrones - Episode 5', 'Game of Thrones', null),
    ]) {
      final c = SubdlTitleCleaner.clean(raw);
      expect((c.title, c.year), (title, year), reason: raw);
    }
  });

  test('ReleaseIni reads the section of its platform', () {
    const ini = '''
; comment
[TV]
version = "v1.0.14"
link=https://example.com/tv.apk
sha256=AB
[Mobile]
version=1.1.0
link='https://example.com/m.apk?a=b'
sha256=cd
[Linux]
version=1.1.0
link=http://example.com/a.tar.gz
sha256=ef
''';
    expect(ReleaseIni.parse(ini, AppPlatform.tv),
      (version: '1.0.14', link: 'https://example.com/tv.apk', sha256: 'ab'));
    expect(ReleaseIni.parse(ini, AppPlatform.mobile)!.link, 'https://example.com/m.apk?a=b');
    expect(ReleaseIni.parse(ini, AppPlatform.linux), isNull);
    expect(ReleaseIni.parse(ini, AppPlatform.macos), isNull);
    expect(ReleaseIni.parse('[TV]\nversion=1\nlink=https://a.b', AppPlatform.tv), isNull);
    expect(ReleaseIni.compare('1.0.10', '1.0.9'), 1);
    expect(ReleaseIni.compare('v1.0', '1.0.0'), 0);
    expect(ReleaseIni.isUpdateRequired('1.0.9', 'v1.0.9'), isFalse);
    expect(ReleaseIni.isUpdateRequired('1.0.9', '1.0.8'), isFalse);
    expect(ReleaseIni.isUpdateRequired('1.0.9', 'v1.0.10'), isTrue);
    expect(ReleaseIni.isUpdateRequired('1.0.9', ''), isFalse);
  });
}
