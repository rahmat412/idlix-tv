import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/player_appearance.dart';
import '../core/player/subtitles.dart';
import '../core/store/player_appearance_store.dart';
import '../core/util/color_math.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/color_picker.dart';
import '../ui/position_editor.dart';
import '../ui/subtitle_overlay.dart';
import 'tv_widgets.dart';

final _store = PlayerAppearanceStore.instance;

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.onPressed, this.selected = false});
  final int color;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fill = Color(color);
    return TvFocusable(
      onPressed: onPressed,
      semanticLabel: ColorMath.toHex(color),
      selected: selected ? true : null,
      builder: (_, focused) => Container(
        width: 36, height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: fill,
          border: Border.all(
            color: focused ? Colors.white : selected ? AppColors.red : Colors.white24,
            width: focused ? 3 : selected ? 2 : 1)),
        child: selected
            ? Icon(Icons.check, size: 18,
                color: fill.computeLuminance() > 0.35 ? Colors.black : Colors.white)
            : null));
  }
}

/// Size, colours and reset; used in Settings and in the player's side panel.
class TvAppearanceControls extends StatelessWidget {
  const TvAppearanceControls({super.key});

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      Wrap(
        spacing: 8, runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center, children: children),
    ]);

  Widget _custom(BuildContext context, int current, bool selected, ValueChanged<int> set,
          {bool alpha = false}) =>
      TvButton(
        label: S.current.colorCustom, icon: Icons.palette, compact: true, selected: selected,
        onPressed: () async {
          final c = await showTvColorPicker(context, initial: current, alpha: alpha);
          if (c == null) return;
          final stored = alpha ? c : c | 0xFF000000;
          set(stored);
          _store.addRecentColor(stored);
        });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _store,
    builder: (context, a, _) {
      final s = S.current;
      void text(int c) => _store.update((a) => a.copyWith(textColor: c));
      void box(int c) => _store.update((a) => a.copyWith(boxColor: c));
      void background(int c) => _store.update((a) => a.copyWith(backgroundColor: c));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
        _section(s.subtitleTextSize, [
          for (final (size, label) in [
            (SubtitleSize.small, s.sizeSmall),
            (SubtitleSize.medium, s.sizeMedium),
            (SubtitleSize.large, s.sizeLarge),
            (SubtitleSize.extraLarge, s.sizeExtraLarge),
          ])
            TvButton(
              label: label, compact: true, selected: a.size == size,
              onPressed: () => _store.update((a) => a.copyWith(size: size))),
        ]),
        _section(s.subtitleTextColor, [
          for (final c in PlayerAppearance.textPresets)
            _Swatch(color: c, selected: a.textColor == c, onPressed: () => text(c)),
          _custom(context, a.textColor,
            !PlayerAppearance.textPresets.contains(a.textColor), text),
        ]),
        _section(s.subtitleBoxColor, [
          for (final (c, label) in [
            (0x00000000, s.boxTransparent),
            (0x80000000, s.boxBlack50),
            (0xC0000000, s.boxBlack75),
            (0xFF000000, s.boxBlackSolid),
          ])
            TvButton(
              label: label, compact: true, selected: a.boxColor == c, onPressed: () => box(c)),
          _custom(context, a.boxColor,
            !PlayerAppearance.boxPresets.contains(a.boxColor), box, alpha: true),
        ]),
        _section(s.playerBgColor, [
          for (final c in PlayerAppearance.backgroundPresets)
            _Swatch(color: c, selected: a.backgroundColor == c, onPressed: () => background(c)),
          _custom(context, a.backgroundColor,
            !PlayerAppearance.backgroundPresets.contains(a.backgroundColor), background),
        ]),
        TvButton(
          label: s.resetAllAppearance, icon: Icons.refresh, compact: true,
          onPressed: _store.resetAll),
      ]);
    });
}

Future<int?> showTvColorPicker(BuildContext context, {required int initial, bool alpha = false}) =>
    showDialog<int>(context: context, builder: (_) => _TvColorPicker(initial, alpha));

class _TvColorPicker extends StatefulWidget {
  const _TvColorPicker(this.initial, this.alpha);
  final int initial;
  final bool alpha;

  @override
  State<_TvColorPicker> createState() => _TvColorPickerState();
}

class _TvColorPickerState extends State<_TvColorPicker> {
  late final _state = ColorPickerState(widget.initial);
  late final _hex = TextEditingController(text: _state.hex);

  /// The panel needs all four arrows, so it only takes them after OK.
  bool _adjusting = false;

  @override
  void initState() {
    super.initState();
    _state.addListener(() {
      if (ColorMath.parseHex(_hex.text) != _state.color) _hex.text = _state.hex;
    });
  }

  @override
  void dispose() {
    _state.dispose();
    _hex.dispose();
    super.dispose();
  }

  KeyEventResult _panelKey(FocusNode _, KeyEvent e) {
    if (isActivateKey(e.logicalKey)) {
      if (e is KeyDownEvent) setState(() => _adjusting = !_adjusting);
      return KeyEventResult.handled;
    }
    if (!_adjusting) return KeyEventResult.ignored;
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    const step = 0.04;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowLeft: _state.set(saturation: _state.saturation - step);
      case LogicalKeyboardKey.arrowRight: _state.set(saturation: _state.saturation + step);
      case LogicalKeyboardKey.arrowUp: _state.set(value: _state.value + step);
      case LogicalKeyboardKey.arrowDown: _state.set(value: _state.value - step);
      default: return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _barKey(KeyEvent e, ValueChanged<int> move) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowLeft: move(-1);
      case LogicalKeyboardKey.arrowRight: move(1);
      default: return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _track(ColorTrack track, double height, FocusOnKeyEventCallback onKey,
          {bool autofocus = false}) =>
      TvFocusable(
        autofocus: autofocus,
        onKeyEvent: onKey,
        builder: (_, focused) => Container(
          height: height,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              width: 2,
              color: !focused
                  ? Colors.transparent
                  : _adjusting && track == ColorTrack.panel
                  ? AppColors.red
                  : Colors.white)),
          child: CustomPaint(size: Size.infinite, painter: ColorTrackPainter(_state, track))));

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return PopScope(
      canPop: !_adjusting,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _adjusting = false);
      },
      child: Dialog(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ListenableBuilder(
            listenable: _state,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Text(s.colorPickerTitle,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Row(spacing: 8, children: [
                  for (final c in [widget.initial, _state.color])
                    Expanded(
                      child: Container(
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(c),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white24)))),
                ]),
                _track(ColorTrack.panel, 130, _panelKey, autofocus: true),
                _track(ColorTrack.hue, 28,
                  (_, e) => _barKey(e, (d) => _state.set(hue: (_state.hue + d * 4) % 360))),
                if (widget.alpha) ...[
                  Text('${s.alphaLabel}: ${(_state.alpha * 100).round()}%',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                  _track(ColorTrack.alpha, 28,
                    (_, e) => _barKey(e, (d) => _state.set(alpha: _state.alpha + d * 0.05))),
                ],
                TvTextField(controller: _hex, hint: s.hexLabel, onChanged: _state.setHex),
                if (_store.recentColors.value.isNotEmpty) ...[
                  Text(s.colorRecent,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                  Wrap(spacing: 8, children: [
                    for (final c in _store.recentColors.value)
                      _Swatch(color: c, onPressed: () => _state.setColor(c)),
                  ]),
                ],
                Row(mainAxisAlignment: MainAxisAlignment.end, spacing: 12, children: [
                  TvButton(label: s.cancel, onPressed: () => Navigator.pop(context)),
                  TvButton(
                    label: s.apply, style: TvButtonStyle.primary,
                    onPressed: () => Navigator.pop(context, _state.color)),
                ]),
              ])))));
  }
}

/// Moves the subtitle with the arrows; OK saves. Pressing down at the bottom
/// edge reaches the buttons.
class TvPositionEditor extends StatefulWidget {
  const TvPositionEditor({super.key, required this.onClose, this.cues});
  final VoidCallback onClose;

  /// The line on screen, if any, instead of the sample.
  final List<SubtitleCue>? cues;

  @override
  State<TvPositionEditor> createState() => _TvPositionEditorState();
}

class _TvPositionEditorState extends State<TvPositionEditor> {
  final _state = PositionEditorState();
  final _surface = FocusNode(debugLabel: 'position surface');
  final _saveNode = FocusNode(debugLabel: 'position save');
  bool _asking = false;

  @override
  void dispose() {
    _state.dispose();
    _surface.dispose();
    _saveNode.dispose();
    super.dispose();
  }

  void _save() {
    _state.commit();
    widget.onClose();
  }

  Future<void> _close() async {
    if (_asking) return;
    if (_state.isDirty) {
      final s = S.current;
      _asking = true;
      final save = await showTvDialog<bool?>(context,
        title: s.discardChangesTitle,
        message: s.discardChangesDesc,
        actions: [(s.keepEditing, null), (s.discard, false), (s.save, true)]);
      _asking = false;
      if (save == null || !mounted) return;
      if (save) _state.commit();
    }
    widget.onClose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (isActivateKey(e.logicalKey)) {
      if (e is KeyDownEvent) _save();
      return KeyEventResult.handled;
    }
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final step = e is KeyRepeatEvent ? 0.035 : 0.01;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowLeft: _state.nudge(-step, 0);
      case LogicalKeyboardKey.arrowRight: _state.nudge(step, 0);
      case LogicalKeyboardKey.arrowUp: _state.nudge(0, -step);
      case LogicalKeyboardKey.arrowDown:
        _state.y >= SafeBounds.maxY - 0.001 ? _saveNode.requestFocus() : _state.nudge(0, step);
      default: return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onButtonsKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    _surface.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: FocusScope(
        child: ListenableBuilder(
          listenable: _state,
          builder: (context, _) => Stack(fit: StackFit.expand, children: [
            Focus(
              focusNode: _surface,
              autofocus: true,
              onKeyEvent: _onKey,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white30)))),
            if (_state.isCentered)
              const Center(child: VerticalDivider(width: 1, color: Colors.white24)),
            SubtitleOverlay(
              cues: widget.cues == null || widget.cues!.isEmpty
                  ? SubtitleOverlay.sample
                  : widget.cues!,
              appearance: _state.draft),
            Align(
              alignment: Alignment.topCenter,
              child: Container(
                margin: const EdgeInsets.only(top: 28),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(16)),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                  Text(_state.summary,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  Text(s.editorHintTv,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                  // Beside the hint so they never cover a subtitle at the bottom.
                  Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: _onButtonsKey,
                    child: Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: [
                      TvButton(
                        label: s.save, compact: true, focusNode: _saveNode,
                        style: TvButtonStyle.primary, onPressed: _save),
                      TvButton(label: s.reset, compact: true, onPressed: _state.reset),
                      TvButton(label: s.back, compact: true, onPressed: _close),
                    ])),
                ]))),
          ]))));
  }
}

class TvPositionEditorPage extends StatelessWidget {
  const TvPositionEditorPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Color(_store.value.backgroundColor),
    // The editor blocks pop(), so its route is removed instead.
    body: Builder(builder: (context) => TvPositionEditor(
      onClose: () => Navigator.of(context).removeRoute(ModalRoute.of(context)!))));
}
