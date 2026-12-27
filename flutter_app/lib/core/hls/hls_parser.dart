import '../util/text.dart';

class HlsVariant {
  const HlsVariant({
    required this.uri,
    this.bandwidth = 0,
    this.width = 0,
    this.height = 0,
    this.codecs,
    this.frameRate = 0,
    this.audioGroup,
  });
  final String uri;
  final int bandwidth, width, height;
  final String? codecs, audioGroup;
  final double frameRate;
}

class HlsAudio {
  const HlsAudio({
    required this.groupId,
    required this.uri,
    this.name,
    this.language,
    this.isDefault = false,
  });
  final String groupId;
  final String? uri, name, language;
  final bool isDefault;

  String get label => name.orNull ?? language.orNull?.toUpperCase() ?? 'Audio';
}

class HlsQuality {
  const HlsQuality(this.height, this.bandwidth, this.label);
  final int height, bandwidth;
  final String label;
}

class HlsMaster {
  const HlsMaster(this.variants, this.audio);
  final List<HlsVariant> variants;
  final List<HlsAudio> audio;

  /// One entry per height, best bitrate, tallest first.
  List<HlsQuality> get qualities {
    final byHeight = <int, HlsVariant>{};
    for (final v in variants) {
      if (v.height <= 0) continue;
      final old = byHeight[v.height];
      if (old == null || v.bandwidth > old.bandwidth) byHeight[v.height] = v;
    }
    final sorted = byHeight.values.toList()..sort((a, b) => b.height - a.height);
    return [for (final v in sorted) HlsQuality(v.height, v.bandwidth, qualityLabel(v.height))];
  }

  HlsVariant? get best => pick(0);

  /// The variant to play for a height cap; 0 means "best available".
  HlsVariant? pick(int maxHeight) {
    if (variants.isEmpty) return null;
    final sorted = [...variants]..sort((a, b) {
      final h = b.height.compareTo(a.height);
      return h != 0 ? h : b.bandwidth.compareTo(a.bandwidth);
    });
    if (maxHeight <= 0) return sorted.first;
    return sorted.firstWhereOrNull((v) => v.height <= maxHeight) ?? sorted.last;
  }

  static String qualityLabel(int h) => switch (h) {
    >= 2160 => '2160p',
    >= 1080 => '1080p',
    >= 720 => '720p',
    >= 480 => '480p',
    > 0 => '${h}p',
    _ => 'HD',
  };
}

class HlsSelection {
  const HlsSelection({
    required this.videoUrl,
    this.audioUrl,
    this.qualityLabel = 'HD',
    this.height = 0,
    this.bandwidth = 0,
  });
  final String videoUrl, qualityLabel;
  final String? audioUrl;
  final int height, bandwidth;
}

class HlsSegment {
  const HlsSegment(this.remoteUrl, this.localPath, {this.isInitOrKey = false});
  final String remoteUrl, localPath;
  final bool isInitOrKey;
}

class ParsedMediaPlaylist {
  const ParsedMediaPlaylist(this.segments, this.content);
  final List<HlsSegment> segments;

  /// The playlist with every URI pointing at its local copy.
  final String content;
}

abstract final class HlsParser {
  static final uriAttribute = RegExp(r'URI="([^"]+)"');

  static bool isMaster(String playlist) => playlist.contains('#EXT-X-STREAM-INF');

  static bool _hasToken(String query) => query.split('&').any((p) => p.startsWith('t='));

  static String _queryOf(String url) => url.substringBefore('#').substringAfter('?', '');

  /// The `t=...` query the CDN requires on every sub-request, or ''.
  static String tokenQuery(String url) {
    final q = _queryOf(url);
    return _hasToken(q) ? q : '';
  }

  static String withToken(String url, String token) {
    if (token.isEmpty || _hasToken(_queryOf(url))) return url;
    return '$url${url.contains('?') ? '&' : '?'}$token';
  }

  static String resolve(String base, String target, String token) =>
      withToken(Uri.parse(base).resolve(target.trim()).toString(), token);

  /// Splits an attribute list, respecting commas inside quotes.
  static Map<String, String> attributes(String line) => {
    for (final m in RegExp(r'([A-Z0-9-]+)=("([^"]*)"|[^,]*)')
        .allMatches(line.substringAfter(':')))
      m[1]!: m[3] ?? m[2]!,
  };

  static HlsMaster parseMaster(String content, String masterUrl, [String? token]) {
    final t = token ?? tokenQuery(masterUrl);
    final variants = <HlsVariant>[];
    final audio = <HlsAudio>[];
    Map<String, String>? pending;
    for (final raw in content.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXT-X-STREAM-INF:')) {
        pending = attributes(line);
      } else if (line.startsWith('#EXT-X-MEDIA:')) {
        final a = attributes(line);
        if (a['TYPE'] != 'AUDIO') continue;
        audio.add(HlsAudio(
          groupId: a['GROUP-ID'] ?? '',
          uri: a['URI'] == null ? null : resolve(masterUrl, a['URI']!, t),
          name: a['NAME'],
          language: a['LANGUAGE'],
          isDefault: a['DEFAULT']?.toUpperCase() == 'YES',
        ));
      } else if (!line.startsWith('#') && pending != null) {
        final size = (pending['RESOLUTION'] ?? '').toLowerCase().split('x');
        variants.add(HlsVariant(
          uri: resolve(masterUrl, line, t),
          bandwidth: int.tryParse(pending['BANDWIDTH'] ?? '') ?? 0,
          width: int.tryParse(size.first) ?? 0,
          height: int.tryParse(size.last) ?? 0,
          codecs: pending['CODECS'],
          frameRate: double.tryParse(pending['FRAME-RATE'] ?? '') ?? 0,
          audioGroup: pending['AUDIO'],
        ));
        pending = null;
      }
    }
    return HlsMaster(variants, audio);
  }

  static HlsSelection selectBest(String content, String masterUrl, [String? token]) {
    final master = parseMaster(content, masterUrl, token);
    final best = master.best;
    if (best == null) return HlsSelection(videoUrl: masterUrl);
    final group = master.audio
        .where((a) => a.groupId == best.audioGroup && a.uri != null)
        .toList();
    final track = group.firstWhereOrNull((a) => a.isDefault) ?? group.firstOrNull;
    return HlsSelection(
      videoUrl: best.uri,
      audioUrl: track?.uri,
      qualityLabel: best.height > 0 && best.height < 480
          ? '${best.height}p'
          : HlsMaster.qualityLabel(best.height > 1080 ? 1080 : best.height),
      height: best.height,
      bandwidth: best.bandwidth,
    );
  }

  /// The CDN disguises segments as images or scripts, so anything unknown is
  /// treated as MPEG-TS.
  static String segmentExtension(String url) {
    final path = url.substringBefore('?').toLowerCase();
    for (final ext in const ['.m4s', '.mp4', '.aac', '.vtt', '.m3u8']) {
      if (path.endsWith(ext)) return ext;
    }
    return '.ts';
  }

  static ParsedMediaPlaylist parseMedia(
    String content,
    String playlistUrl, {
    String? token,
    String prefix = 'seg',
  }) {
    final t = token ?? tokenQuery(playlistUrl);
    final segments = <HlsSegment>[];
    final out = <String>[];
    // Byte-range playlists reuse one URI, so identical URLs share one file.
    final known = <String, String>{};
    var inits = 0, keys = 0, media = 0;
    var ended = false;

    String local(String url, bool special, String Function() name) =>
        known.putIfAbsent(url, () {
          final path = 'segments/${name()}';
          segments.add(HlsSegment(url, path, isInitOrKey: special));
          return path;
        });

    for (final raw in content.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final isMap = line.startsWith('#EXT-X-MAP:');
      if (isMap || line.startsWith('#EXT-X-KEY:')) {
        final m = uriAttribute.firstMatch(line);
        if (m == null) {
          out.add(line);
          continue;
        }
        final path = local(
          resolve(playlistUrl, m[1]!, t),
          true,
          () => isMap ? '${prefix}_init_${inits++}.mp4' : '${prefix}_key_${keys++}.bin',
        );
        out.add(line.replaceRange(m.start, m.end, 'URI="$path"'));
      } else if (line.startsWith('#')) {
        ended |= line.startsWith('#EXT-X-ENDLIST');
        out.add(line);
      } else {
        final url = resolve(playlistUrl, line, t);
        out.add(local(
          url,
          false,
          () => '${prefix}_${(media++).toString().padLeft(5, '0')}${segmentExtension(url)}',
        ));
      }
    }
    if (!ended && segments.isNotEmpty) out.add('#EXT-X-ENDLIST');
    return ParsedMediaPlaylist(segments, '${out.join('\n')}\n');
  }

  static String buildLocalMaster({
    required String videoFile,
    required String audioFile,
    int bandwidth = 0,
    int height = 0,
  }) {
    final bw = bandwidth > 0 ? bandwidth : 2500000;
    final res = height > 0 ? ',RESOLUTION=${height * 16 ~/ 9}x$height' : '';
    return [
      '#EXTM3U',
      '#EXT-X-VERSION:3',
      '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="Default",DEFAULT=YES,AUTOSELECT=YES,URI="$audioFile"',
      '#EXT-X-STREAM-INF:BANDWIDTH=$bw$res,AUDIO="audio"',
      videoFile,
      '',
    ].join('\n');
  }
}
