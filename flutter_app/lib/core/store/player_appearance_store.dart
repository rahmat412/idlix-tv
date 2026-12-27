import 'package:flutter/foundation.dart';

import '../models/player_appearance.dart';
import 'prefs.dart';

class PlayerAppearanceStore extends ValueNotifier<PlayerAppearance> {
  PlayerAppearanceStore._() : super(const PlayerAppearance());
  static final instance = PlayerAppearanceStore._();
  static const _maxRecent = 6;

  final recentColors = ValueNotifier<List<int>>(const []);

  void load() {
    final p = Prefs.instance;
    value = PlayerAppearance(
      backgroundColor: p.getInt('bg_color') ?? PlayerAppearance.defaultBackground,
      textColor: p.getInt('sub_text_color') ?? PlayerAppearance.defaultText,
      boxColor: p.getInt('sub_box_color') ?? PlayerAppearance.defaultBox,
      size: SubtitleSize.fromKey(p.getString('sub_size')),
      posX: p.getDouble('sub_pos_x') ?? PlayerAppearance.defaultPosX,
      posY: p.getDouble('sub_pos_y') ?? PlayerAppearance.defaultPosY,
    ).clamped();
    recentColors.value = [
      for (final s in p.getStringList('recent_custom_colors') ?? const <String>[])
        ?int.tryParse(s, radix: 16),
    ].take(_maxRecent).toList();
  }

  void update(PlayerAppearance Function(PlayerAppearance) transform) {
    final a = value = transform(value).clamped();
    Prefs.instance
      ..setInt('bg_color', a.backgroundColor)
      ..setInt('sub_text_color', a.textColor)
      ..setInt('sub_box_color', a.boxColor)
      ..setString('sub_size', a.size.key)
      ..setDouble('sub_pos_x', a.posX)
      ..setDouble('sub_pos_y', a.posY);
  }

  void addRecentColor(int color) {
    recentColors.value =
        [color, ...recentColors.value.where((c) => c != color)].take(_maxRecent).toList();
    Prefs.instance.setStringList(
      'recent_custom_colors',
      [for (final c in recentColors.value) c.toRadixString(16)],
    );
  }

  void resetPosition() => update((a) => a.copyWith(
    posX: PlayerAppearance.defaultPosX,
    posY: PlayerAppearance.defaultPosY,
  ));

  void resetAll() => update((_) => const PlayerAppearance());
}
