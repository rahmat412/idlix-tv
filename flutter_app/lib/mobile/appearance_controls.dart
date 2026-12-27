import 'package:material_ui/material_ui.dart';

import '../core/models/player_appearance.dart';
import '../core/store/player_appearance_store.dart';
import '../core/util/color_math.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/color_picker.dart';
import '../ui/subtitle_overlay.dart';

final _store = PlayerAppearanceStore.instance;

class OptionPill extends StatelessWidget {
  const OptionPill({super.key, required this.text, required this.selected, required this.onTap, this.icon});
  final String text;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 44,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.red.withValues(alpha: 0.2) : AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.red : Colors.white.withValues(alpha: 0.08),
            width: selected ? 1.5 : 1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
          if (icon != null) Icon(icon, size: 16),
          Flexible(
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12, fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
          ),
        ]),
      ),
    ),
  );
}

Widget _pillGrid(List<Widget> pills) => Column(spacing: 8, children: [
  for (var i = 0; i < pills.length; i += 2)
    Row(spacing: 8, children: [
      Expanded(child: pills[i]),
      if (i + 1 < pills.length) Expanded(child: pills[i + 1]),
    ]),
]);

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
        radius: 24,
        child: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: custom && !selected ? AppColors.surfaceVariant : fill,
            border: Border.all(
              color: selected ? AppColors.red : Colors.white.withValues(alpha: 0.25),
              width: selected ? 2.5 : 1)),
          child: icon == null
              ? null
              : Icon(icon, size: 18, color: selected && light ? Colors.black : Colors.white),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.label, this.child);
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      child,
    ],
  );
}

/// Background (optional), size, text colour and box colour pickers.
class AppearanceControls extends StatelessWidget {
  const AppearanceControls({super.key, this.showBackground = true});
  final bool showBackground;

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
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
      final customBox = !PlayerAppearance.boxPresets.contains(a.boxColor);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
        if (showBackground)
          _swatches(context,
            title: s.playerBgColor,
            current: a.backgroundColor,
            presets: PlayerAppearance.backgroundPresets,
            apply: (a, c) => a.copyWith(backgroundColor: c)),
        _Section(s.subtitleTextSize, _pillGrid([
          for (final v in SubtitleSize.values)
            OptionPill(
              text: _sizeLabel(v),
              selected: a.size == v,
              onTap: () => _store.update((a) => a.copyWith(size: v))),
        ])),
        _swatches(context,
          title: s.subtitleTextColor,
          current: a.textColor,
          presets: PlayerAppearance.textPresets,
          apply: (a, c) => a.copyWith(textColor: c)),
        _Section(s.subtitleBoxColor, Column(spacing: 8, children: [
          _pillGrid([
            for (final (color, label) in [
              (0x00000000, s.boxTransparent),
              (0x80000000, s.boxBlack50),
              (0xC0000000, s.boxBlack75),
              (0xFF000000, s.boxBlackSolid),
            ])
              OptionPill(
                text: label,
                selected: a.boxColor == color,
                onTap: () => _store.update((a) => a.copyWith(boxColor: color))),
          ]),
          OptionPill(
            icon: Icons.palette,
            text: customBox
                ? '${s.colorCustom} (${ColorMath.toHex(a.boxColor, includeAlpha: true)})'
                : s.colorCustom,
            selected: customBox,
            onTap: () async {
              final c = await showColorPicker(context,
                title: s.subtitleBoxColor, initial: a.boxColor, alpha: true);
              if (c != null) _store.update((a) => a.copyWith(boxColor: c));
            },
          ),
        ])),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.playerAppearanceHeader,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(s.playerAppearanceDesc,
              style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
          ]),
          ValueListenableBuilder(
            valueListenable: _store,
            builder: (_, a, _) => ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: Color(a.backgroundColor),
                  child: Stack(fit: StackFit.expand, children: [
                    const VideoFrameHint(),
                    SubtitleOverlay(cues: SubtitleOverlay.sample, appearance: a),
                  ]),
                ),
              ),
            ),
          ),
          const AppearanceControls(),
          ValueListenableBuilder(
            valueListenable: _store,
            builder: (_, a, _) => Wrap(
              spacing: 12,
              children: [
                Text(s.subtitlePosition,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text('X: ${(a.posX * 100).round()}% • Y: ${(a.posY * 100).round()}%',
                  style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
              ],
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.surfaceVariant, foregroundColor: Colors.white),
              onPressed: onEditPosition,
              child: Text(s.adjustSubtitlePosition)),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _store.resetAll,
              icon: const Icon(Icons.refresh, size: 16),
              label: Text(s.resetAllAppearance, style: const TextStyle(fontSize: 12))),
          ),
        ]),
      ),
    );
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
