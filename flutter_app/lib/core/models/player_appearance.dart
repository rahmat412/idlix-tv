enum SubtitleSize {
  small('SMALL', 0.040, 0.08),
  medium('MEDIUM', 0.0533, 0.10),
  large('LARGE', 0.065, 0.12),
  extraLarge('EXTRA_LARGE', 0.080, 0.15);

  const SubtitleSize(this.key, this.fraction, this.minY);

  /// Persisted identifier.
  final String key;

  /// Text size as a fraction of the player height.
  final double fraction;

  /// Highest position that still keeps the text on screen.
  final double minY;

  static SubtitleSize fromKey(String? key) =>
      values.firstWhere((s) => s.key == key, orElse: () => medium);
}

class PlayerAppearance {
  const PlayerAppearance({
    this.backgroundColor = defaultBackground,
    this.textColor = defaultText,
    this.boxColor = defaultBox,
    this.size = SubtitleSize.medium,
    this.posX = defaultPosX,
    this.posY = defaultPosY,
  });

  static const defaultBackground = 0xFF000000;
  static const defaultText = 0xFFFFFFFF;
  static const defaultBox = 0x00000000;
  static const defaultPosX = 0.50;
  static const defaultPosY = 0.92;

  static const backgroundPresets = [
    0xFF000000, 0xFF121212, 0xFF0B192C, 0xFF0D2818, 0xFF1D1128, 0xFF1C130D,
  ];
  static const textPresets = [
    0xFFFFFFFF, 0xFFFFEB3B, 0xFF00E5FF, 0xFF69F0AE, 0xFFFFAB40, 0xFFE0E0E0,
  ];
  static const boxPresets = [0x00000000, 0x80000000, 0xC0000000, 0xFF000000];

  final int backgroundColor, textColor, boxColor;
  final SubtitleSize size;
  final double posX, posY;

  PlayerAppearance copyWith({
    int? backgroundColor, int? textColor, int? boxColor,
    SubtitleSize? size, double? posX, double? posY,
  }) => PlayerAppearance(
    backgroundColor: backgroundColor ?? this.backgroundColor,
    textColor: textColor ?? this.textColor,
    boxColor: boxColor ?? this.boxColor,
    size: size ?? this.size,
    posX: posX ?? this.posX,
    posY: posY ?? this.posY,
  );

  PlayerAppearance clamped() {
    final (x, y) = SafeBounds.clamp(posX, posY, size);
    return copyWith(posX: x, posY: y);
  }
}

abstract final class SafeBounds {
  static const minX = 0.15, maxX = 0.85, maxY = 0.95;
  static const centerX = 0.50, snapThreshold = 0.018;

  static (double, double) clamp(double x, double y, [SubtitleSize size = SubtitleSize.medium]) =>
      (x.clamp(minX, maxX), y.clamp(size.minY, maxY));

  static double snapX(double x) => (x - centerX).abs() <= snapThreshold ? centerX : x;
}
