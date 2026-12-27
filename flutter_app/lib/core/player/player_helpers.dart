import 'dart:math';

import '../util/text.dart';

String formatClock(int ms) {
  if (ms <= 0) return '00:00';
  final total = ms ~/ 1000;
  final s = (total % 60).toString().padLeft(2, '0');
  final m = ((total ~/ 60) % 60).toString().padLeft(2, '0');
  final h = total ~/ 3600;
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

abstract final class JumpToTime {
  /// Parses `mm:ss` or `h:mm:ss`; null when malformed or past the end.
  static int? parse(String raw, int durationMs) {
    if (durationMs <= 0) return null;
    final parts = raw.trim().split(':');
    if (parts.length < 2 || parts.length > 3) return null;
    final numbers = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null || n < 0) return null;
      numbers.add(n);
    }
    final h = numbers.length == 3 ? numbers.removeAt(0) : 0;
    final [m, s] = numbers;
    if (m >= 60 || s >= 60) return null;
    final total = (h * 3600 + m * 60 + s) * 1000;
    return total > durationMs ? null : total;
  }
}

abstract final class PlaybackSpeed {
  static const min = 0.25;
  static const max = 5.0;
  static const normal = 1.0;
  static const presets = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  static double clamp(double speed) =>
      speed.isFinite ? speed.clamp(min, max) : normal;

  static double? parseCustom(String raw) {
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    return v == null || !v.isFinite ? null : clamp(v);
  }

  static String format(double speed) => '${clamp(speed).toStringAsFixed(2)}x';
}

abstract final class RefreshRate {
  static const maxDifferenceFps = 2.0;

  static double? choose(double videoFps, List<double> supported) {
    if (videoFps <= 0 || !videoFps.isFinite || supported.isEmpty) return null;
    final closest = supported.reduce(
      (a, b) => (a - videoFps).abs() <= (b - videoFps).abs() ? a : b,
    );
    return (closest - videoFps).abs() > maxDifferenceFps ? null : closest;
  }
}

abstract final class UpNextQueue {
  static List<int> order(int currentIndex, int size, {bool shuffle = false, int seed = 0}) {
    if (size <= 0 || currentIndex < 0 || currentIndex >= size - 1) return const [];
    final rest = [for (var i = currentIndex + 1; i < size; i++) i];
    if (shuffle) rest.shuffle(Random(seed));
    return rest;
  }

  static int? nextIndex(int currentIndex, int size, {bool shuffle = false, int seed = 0}) =>
      order(currentIndex, size, shuffle: shuffle, seed: seed).firstOrNull;

  static String label(int season, int episode, String name) =>
      'S${season}E$episode — $name';
}

class VideoInfo {
  const VideoInfo({
    required this.resolution,
    required this.codec,
    required this.bitrate,
    required this.frameRate,
    required this.audio,
    required this.duration,
  });

  factory VideoInfo.build({
    int width = 0,
    int height = 0,
    String? codec,
    int bitrateBps = 0,
    double frameRateFps = 0,
    String? audioCodec,
    String? audioLanguage,
    int durationMs = 0,
  }) => VideoInfo(
    resolution: width > 0 && height > 0 ? '$width × $height' : _none,
    codec: codec.orNull ?? _none,
    bitrate: formatBitrate(bitrateBps),
    frameRate: frameRateFps > 0 && frameRateFps.isFinite
        ? '${frameRateFps.toStringAsFixed(0)} fps'
        : _none,
    audio: formatAudio(audioCodec, audioLanguage),
    duration: durationMs <= 0 ? _none : formatClock(durationMs),
  );

  static const _none = '—';
  final String resolution, codec, bitrate, frameRate, audio, duration;

  static String formatBitrate(int bps) {
    if (bps <= 0) return _none;
    return bps >= 1000000
        ? '${(bps / 1000000).toStringAsFixed(1)} Mbps'
        : '${bps ~/ 1000} kbps';
  }

  static String formatAudio(String? codec, String? language) {
    final c = codec.orNull, l = language.orNull;
    if (c != null && l != null) return '$c ($l)';
    return c ?? l ?? _none;
  }
}
