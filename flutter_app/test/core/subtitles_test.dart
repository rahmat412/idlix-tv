import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/playback.dart';
import 'package:idlix/core/models/player_appearance.dart';
import 'package:idlix/core/player/subtitles.dart';

void main() {
  test('parses SubRip with BOM, CRLF, tags and a missing separator', () {
    final cues = SubtitleParser.parse(
      '\uFEFF1\r\n00:00:01,000 --> 00:00:02,500\r\n<i>Halo</i>\r\ndunia\r\n\r\n'
      '2\r\n00:00:03,000 --> 00:00:04,000\r\n{\\an8}A &amp; B\r\n'
      '00:00:05,000 --> 00:00:06,000\r\nC\r\n');
    expect(cues.map((c) => (c.startMs, c.endMs, c.text)), [
      (1000, 2500, 'Halo\ndunia'), (3000, 4000, 'A & B'), (5000, 6000, 'C'),
    ]);
  });

  test('parses WebVTT settings and short timestamps', () {
    final cues = SubtitleParser.parse(
      'WEBVTT\n\n01:02.000 --> 01:03.000 line:10% position:20%\nTop\n\n'
      '1:00:00.000 --> 1:00:01.000 line:-2\nLow\n');
    expect((cues[0].startMs, cues[0].line, cues[0].lineIsPercent, cues[0].position),
        (62000, .1, true, .2));
    expect((cues[1].startMs, cues[1].line, cues[1].lineIsPercent), (3600000, -2, false));
  });

  test('timeline returns every overlapping cue', () {
    final t = CueTimeline(const [
      SubtitleCue(0, 1000, 'a'), SubtitleCue(500, 2000, 'b'), SubtitleCue(3000, 4000, 'c'),
    ]);
    List<String> at(int ms) => [for (final c in t.at(ms)) c.text];
    expect(at(600), ['a', 'b']);
    expect(at(1000), ['b']);
    expect(at(2500), isEmpty);
    expect(at(3000), ['c']);
  });

  test('default cues merge at the chosen position, authored ones shift', () {
    const a = PlayerAppearance(posX: .4, posY: .5);
    final out = CueRepositioner.apply(const [
      SubtitleCue(0, 1, 'x'), SubtitleCue(0, 1, 'y'),
      SubtitleCue(0, 1, 'z', line: .9, lineIsPercent: true, position: .5),
    ], a);
    expect(out.map((c) => c.text), ['z', 'x\ny']);
    expect((out[1].x, out[1].y), (.4, .5));
    expect(out[0].x, closeTo(.4, 1e-9));
    expect(out[0].y, closeTo(.48, 1e-9));
  });

  test('default track prefers the device language', () {
    const en = SubtitleTrack(lang: 'en'), id = SubtitleTrack(lang: 'id'), fr = SubtitleTrack(lang: 'fr');
    expect(SubtitleTrack.pickDefault([en, id], 'id'), id);
    expect(SubtitleTrack.pickDefault([fr, en], 'id'), en);
    expect(SubtitleTrack.pickDefault([fr], 'id'), fr);
    expect(SubtitleTrack.pickDefault([], 'id'), isNull);
  });
}
