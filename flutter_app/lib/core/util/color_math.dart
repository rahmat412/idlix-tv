import 'dart:math' as math;

/// Colours are 32-bit unsigned ARGB ints (0xAARRGGBB).
abstract final class ColorMath {
  static int hsvToArgb(double hue, double saturation, double value, [double alpha = 1]) {
    final h = hue % 360; // Dart's % is already non-negative.
    final s = saturation.clamp(0.0, 1.0);
    final v = value.clamp(0.0, 1.0);
    final a = (alpha.clamp(0.0, 1.0) * 255).round();
    final c = v * s;
    final x = c * (1 - ((h / 60) % 2 - 1).abs());
    final m = v - c;
    final (r, g, b) = switch (h ~/ 60) {
      0 => (c, x, 0.0),
      1 => (x, c, 0.0),
      2 => (0.0, c, x),
      3 => (0.0, x, c),
      4 => (x, 0.0, c),
      _ => (c, 0.0, x),
    };
    int ch(double p) => ((p + m) * 255).round().clamp(0, 255);
    return (a << 24) | (ch(r) << 16) | (ch(g) << 8) | ch(b);
  }

  static ({double h, double s, double v, double a}) argbToHsv(int color) {
    final a = ((color >> 24) & 0xFF) / 255;
    final r = ((color >> 16) & 0xFF) / 255;
    final g = ((color >> 8) & 0xFF) / 255;
    final b = (color & 0xFF) / 255;
    final hi = math.max(r, math.max(g, b));
    final lo = math.min(r, math.min(g, b));
    final delta = hi - lo;
    var h = 0.0;
    if (delta != 0) {
      if (hi == r) {
        h = 60 * (((g - b) / delta) % 6);
      } else if (hi == g) {
        h = 60 * ((b - r) / delta + 2);
      } else {
        h = 60 * ((r - g) / delta + 4);
      }
    }
    return (h: h, s: hi == 0 ? 0 : delta / hi, v: hi, a: a);
  }

  static int withAlpha(int color, double alpha) =>
      (color & 0x00FFFFFF) | ((alpha.clamp(0.0, 1.0) * 255).round() << 24);

  static String toHex(int color, {bool includeAlpha = false}) => includeAlpha
      ? '#${(color & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0').toUpperCase()}'
      : '#${(color & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static int? parseHex(String hex) {
    final s = hex.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(s)) return null;
    return switch (s.length) {
      6 => 0xFF000000 | int.parse(s, radix: 16),
      8 => int.parse(s, radix: 16),
      _ => null,
    };
  }
}
