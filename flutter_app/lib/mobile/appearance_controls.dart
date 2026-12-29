import 'package:material_ui/material_ui.dart';

import '../core/models/player_appearance.dart';
import '../core/store/player_appearance_store.dart';
import '../core/util/color_math.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/color_picker.dart';
import '../ui/subtitle_overlay.dart';
import 'setting_rows.dart';

final _store = PlayerAppearanceStore.instance;

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.onTap, this.custom = false});
  final int color;
  final bool selected, custom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = Color(color | 0xFF000000);
    final light = fill.computeLuminance() > 0.35;
    final icon = selected ? Icons.check : (custom ? Icons.palette : null);
    return Semantics(
      button: true,
      selected: selected,
      label: custom ? S.current.colorCustom : ColorMath.toHex(color),
      child: InkResponse(
        onTap: onTap,
        radius: 20,
        child: Container(
          width: 28, height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: custom && !selected ? AppColors.surfaceVariant : fill,
            border: Border.all(
              color: selected ? AppColors.red : Colors.white.withValues(alpha: 0.25),
              width: selected ? 2.5 : 1)),
          child: icon == null
              ? null
              : Icon(icon, size: 15, color: selected && light ? Colors.black : Colors.white),
        ),
      ),
    );
  }
}

/// The control moves below the label when both do not fit on one line.
class _Section extends StatelessWidget {
  const _Section(this.label, this.child);
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(minHeight: 42),
    alignment: Alignment.centerLeft,
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12, runSpacing: 6,
        children: [Text(label, style: const TextStyle(fontSize: 14)), child])));
}

/// Background (optional), size, text colour and box colour pickers.
class AppearanceControls extends StatelessWidget {
  const AppearanceControls({super.key, this.showBackground = true});
  final bool showBackground;

  /// Opens the colour picker; not a colour itself.
  static const _ownColor = -1;

  static String _sizeLabel(SubtitleSize v) => switch (v) {
    SubtitleSize.small => S.current.sizeSmall,
    SubtitleSize.medium => S.current.sizeMedium,
    SubtitleSize.large => S.current.sizeLarge,
    SubtitleSize.extraLarge => S.current.sizeExtraLarge,
  };

  Widget _swatches(
    BuildContext context, {
    required String title,
    required int current,
    required List<int> presets,
    required PlayerAppearance Function(PlayerAppearance, int) apply,
  }) {
    void set(int c) => _store.update((a) => apply(a, c));
    return _Section(title, Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        for (final c in presets)
          _Swatch(color: c, selected: c == current, onTap: () => set(c)),
        _Swatch(
          color: current,
          custom: true,
          selected: !presets.contains(current),
          onTap: () async {
            final c = await showColorPicker(context, title: title, initial: current);
            if (c != null) set(c | 0xFF000000);
          },
        ),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _store,
    builder: (context, a, _) {
      final s = S.current;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Section(s.subtitleTextSize, ChoiceButton(
          a.size, SubtitleSize.values, label: _sizeLabel,
          (v) => _store.update((a) => a.copyWith(size: v)))),
        _swatches(context,
          title: s.subtitleTextColor,
          current: a.textColor,
          presets: PlayerAppearance.textPresets,
          apply: (a, c) => a.copyWith(textColor: c)),
        _Section(s.subtitleBoxColor, ChoiceButton(
          a.boxColor, const [...PlayerAppearance.boxPresets, _ownColor],
          current: PlayerAppearance.boxPresets.contains(a.boxColor)
              ? null
              : ColorMath.toHex(a.boxColor, includeAlpha: true),
          label: (color) => switch (color) {
            0x00000000 => s.boxTransparent,
            0x80000000 => s.boxBlack50,
            0xC0000000 => s.boxBlack75,
            0xFF000000 => s.boxBlackSolid,
            _ => '${s.colorCustom}…',
          },
          (color) async {
            final c = color != _ownColor ? color : await showColorPicker(context,
              title: s.subtitleBoxColor, initial: a.boxColor, alpha: true);
            if (c != null) _store.update((a) => a.copyWith(boxColor: c));
          })),
        if (showBackground)
          _swatches(context,
            title: s.playerBgColor,
            current: a.backgroundColor,
            presets: PlayerAppearance.backgroundPresets,
            apply: (a, c) => a.copyWith(backgroundColor: c)),
      ]);
    },
  );
}

/// The settings card: live preview, controls, position and reset.
class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key, required this.onEditPosition});
  final VoidCallback onEditPosition;

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return SettingsCard(title: s.subtitlesHeader, children: [
      ValueListenableBuilder(
        valueListenable: _store,
        builder: (_, a, _) => Row(spacing: 12, children: [
          Expanded(
            flex: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: Color(a.backgroundColor),
                  child: Stack(fit: StackFit.expand, children: [
                    const VideoFrameHint(),
                    SubtitleOverlay(cues: SubtitleOverlay.sample, appearance: a),
                  ]))))),
          Expanded(
            flex: 2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
              Text('X ${(a.posX * 100).round()}% • Y ${(a.posY * 100).round()}%',
                style: const TextStyle(fontSize: 11, color: AppColors.textDim)),
              SmallButton(s.adjustPosition, onEditPosition),
              SmallButton(s.reset, _store.resetAll),
            ])),
        ])),
      const SizedBox(height: 4),
      const AppearanceControls(),
    ]);
  }
}

/// Stands in for a wide film inside the 16:9 screen.
class VideoFrameHint extends StatelessWidget {
  const VideoFrameHint({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: 2.39,
      child: Container(
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF1B2735), Color(0xFF3A4A5E)])),
        child: const Text('2.39:1',
          style: TextStyle(fontSize: 11, color: Colors.white24)),
      ),
    ),
  );
}

Future<int?> showColorPicker(
  BuildContext context, {
  required String title,
  required int initial,
  bool alpha = false,
}) async {
  // A fully transparent start would make every change invisible.
  final start = alpha && (initial >> 24) & 0xFF == 0 ? initial | 0x80000000 : initial;
  final picked = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _ColorSheet(title: title, initial: start, alpha: alpha),
  );
  if (picked != null) _store.addRecentColor(picked);
  return picked;
}

class _ColorSheet extends StatefulWidget {
  const _ColorSheet({required this.title, required this.initial, required this.alpha});
  final String title;
  final int initial;
  final bool alpha;

  @override
  State<_ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<_ColorSheet> {
  late final _state = ColorPickerState(widget.initial);
  late final _hex = TextEditingController(text: _state.hex);
  bool _invalid = false;
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _state.addListener(() {
      if (!_typing) _hex.text = _state.hex;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _state.dispose();
    _hex.dispose();
    super.dispose();
  }

  Widget _track(ColorTrack track, double height, void Function(double x, double y) onPick) =>
      SizedBox(
        height: height,
        child: LayoutBuilder(builder: (_, box) {
          void pick(Offset p) => onPick(
            (p.dx / box.maxWidth).clamp(0.0, 1.0), (p.dy / height).clamp(0.0, 1.0));
          return GestureDetector(
            onPanDown: (d) => pick(d.localPosition),
            onPanUpdate: (d) => pick(d.localPosition),
            child: CustomPaint(
              size: Size.infinite, painter: ColorTrackPainter(_state, track)),
          );
        }),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
        Row(children: [
          Expanded(
            child: Text(widget.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: Color(_state.color),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24))),
        ]),
        _track(ColorTrack.panel, 180, (x, y) => _state.set(saturation: x, value: 1 - y)),
        _track(ColorTrack.hue, 24, (x, _) => _state.set(hue: x * 360)),
        if (widget.alpha) ...[
          Text('${s.alphaLabel} ${(_state.alpha * 100).round()}%',
            style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
          _track(ColorTrack.alpha, 24, (x, _) => _state.set(alpha: x)),
        ],
        TextField(
          controller: _hex,
          decoration: InputDecoration(
            labelText: s.hexLabel, errorText: _invalid ? s.hexInvalid : null),
          onChanged: (v) {
            _typing = true;
            final ok = _state.setHex(v);
            _typing = false;
            setState(() => _invalid = !ok);
          },
        ),
        if (_store.recentColors.value.isNotEmpty)
          _Section(s.colorRecent, Row(spacing: 10, children: [
            for (final c in _store.recentColors.value)
              _Swatch(color: c, selected: c == _state.color, onTap: () => _state.setColor(c)),
          ])),
        Row(spacing: 12, children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context), child: Text(s.cancel))),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _state.color), child: Text(s.apply))),
        ]),
      ]),
    );
  }
}
