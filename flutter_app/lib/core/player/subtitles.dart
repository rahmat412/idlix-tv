import 'dart:convert';
import 'dart:io';

import '../hls/hls_parser.dart';
import '../models/playback.dart';
import '../models/player_appearance.dart';
import '../net/api_client.dart';

class SubtitleCue {
  const SubtitleCue(this.startMs, this.endMs, this.text, {this.line, this.lineIsPercent = false, this.position});
  final int startMs, endMs;
  final String text;

  /// WebVTT `line:`; a 0..1 fraction when [lineIsPercent], else a line number.
  final double? line;
  final bool lineIsPercent;

  /// WebVTT `position:` as a 0..1 fraction.
  final double? position;
}

/// A cue placed inside the video box: [x] is the text centre, [y] its anchor.
class PositionedCue {
  const PositionedCue(this.text, this.x, this.y, {this.anchorBottom = true});
  final String text;
  final double x, y;
  final bool anchorBottom;
}

abstract final class SubtitleParser {
  static final _timing = RegExp(
    r'((?:\d+:)?\d{1,2}:\d{2}[.,]\d{1,3})\s*-->\s*((?:\d+:)?\d{1,2}:\d{2}[.,]\d{1,3})(.*)',
  );

  /// Handles both SubRip and WebVTT.
  static List<SubtitleCue> parse(String raw) {
    final lines = const LineSplitter().convert(raw.replaceFirst('\uFEFF', ''));
    final cues = <SubtitleCue>[];
    for (var i = 0; i < lines.length; i++) {
      final m = _timing.firstMatch(lines[i]);
      if (m == null) continue;
      final text = <String>[];
      while (i + 1 < lines.length && lines[i + 1].trim().isNotEmpty) {
        // A missing blank separator must not swallow the next cue.
        if (_timing.hasMatch(lines[i + 1])) break;
        text.add(lines[++i]);
      }
      final (:line, :percent, :position) = _settings(m[3]!);
      final body = _clean(text.join('\n'));
      final start = _ms(m[1]!), end = _ms(m[2]!);
      if (body.isEmpty || end <= start) continue;
      cues.add(SubtitleCue(start, end, body, line: line, lineIsPercent: percent, position: position));
    }
    cues.sort((a, b) => a.startMs.compareTo(b.startMs));
    return cues;
  }

  static ({double? line, bool percent, double? position}) _settings(String raw) {
    double? line, position;
    var percent = false;
    for (final s in raw.trim().split(RegExp(r'\s+'))) {
      final kv = s.split(':');
      if (kv.length != 2) continue;
      final v = kv[1].split(',').first;
      final n = double.tryParse(v.replaceAll('%', ''));
      if (n == null) continue;
      if (kv[0] == 'line') {
        percent = v.endsWith('%');
        line = percent ? n / 100 : n;
      } else if (kv[0] == 'position') {
        position = n / 100;
      }
    }
    return (line: line, percent: percent, position: position);
  }

  static int _ms(String t) {
    final parts = t.replaceAll(',', '.').split(':');
    var seconds = 0.0;
    for (final p in parts) {
      seconds = seconds * 60 + double.parse(p);
    }
    return (seconds * 1000).round();
  }

  static String _clean(String s) => s
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'\{\\[^}]*\}'), '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lrm;', '')
      .replaceAll('&rlm;', '')
      .replaceAll('&amp;', '&')
      .trim();

  static Future<List<SubtitleCue>> load(SubtitleTrack track, String masterUrl) async {
    final uri = Uri.parse(track.path);
    if (uri.scheme == 'file') {
      return parse(utf8.decode(await File.fromUri(uri).readAsBytes(), allowMalformed: true));
    }
    final url = HlsParser.resolve(masterUrl, track.path, HlsParser.tokenQuery(masterUrl));
    return parse(await ApiClient.instance.fetchText(Uri.parse(url), cdn: true));
  }
}

/// Finds the cues on screen at a position; assumes cues sorted by start.
class CueTimeline {
  CueTimeline(this.cues);
  final List<SubtitleCue> cues;

  List<SubtitleCue> at(int ms) {
    var lo = 0, hi = cues.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      cues[mid].startMs <= ms ? lo = mid + 1 : hi = mid;
    }
    final out = <SubtitleCue>[];
    // Overlaps are short; looking back a handful of cues is enough.
    for (var i = lo - 1; i >= 0 && i >= lo - 12; i--) {
      if (cues[i].endMs > ms) out.insert(0, cues[i]);
    }
    return out;
  }
}

abstract final class CueRepositioner {
  static List<PositionedCue> apply(List<SubtitleCue> cues, PlayerAppearance a) {
    if (cues.isEmpty) return const [];
    final (x, y) = SafeBounds.clamp(a.posX, a.posY, a.size);
    final minY = a.size.minY;
    const maxY = SafeBounds.maxY;
    final out = <PositionedCue>[];
    final plain = <String>[];
    for (final c in cues) {
      final line = c.line;
      if (line == null) {
        plain.add(c.text);
        continue;
      }
      final cx = c.position == null
          ? x
          : (c.position! + x - PlayerAppearance.defaultPosX)
              .clamp(SafeBounds.minX, SafeBounds.maxX);
      final base = c.lineIsPercent
          ? line
          : line < 0
          ? (PlayerAppearance.defaultPosY + (line + 1) * 0.055).clamp(minY, maxY)
          : (0.08 + line * 0.055).clamp(minY, maxY);
      out.add(PositionedCue(
        c.text, cx,
        (base + y - PlayerAppearance.defaultPosY).clamp(minY, maxY),
        anchorBottom: !c.lineIsPercent && line < 0,
      ));
    }
    // Concurrent default cues are merged so they never overlap.
    if (plain.isNotEmpty) out.add(PositionedCue(plain.join('\n'), x, y));
    return out;
  }
}
