import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/player/player_helpers.dart';
import '../core/store/player_settings_store.dart';
import '../l10n/strings.dart';
import '../playback/player_engine.dart';
import '../playback/volume_boost.dart';
import '../ui/app_colors.dart';
import 'player_view.dart';

Future<T?> showPlayerSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (c) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.85),
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
          child: builder(c)),
      ),
    );

/// Computers. Tablets and phones are made for fingers, even with a mouse attached.
bool get usesMouse => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// Over a video: a sheet for fingers, a small panel above the buttons for a mouse.
Future<T?> showPlayerPanel<T>(BuildContext context, WidgetBuilder builder) {
  if (!usesMouse) return showPlayerSheet(context, builder);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (_, shown, _, child) => FadeTransition(opacity: shown, child: child),
    pageBuilder: (c, _, _) => Align(
      alignment: Alignment.bottomRight,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 16, 24, 112),
        child: Material(
          color: const Color(0xF2202024),
          elevation: 16,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440, maxHeight: 520),
            child: Padding(padding: const EdgeInsets.only(top: 8), child: builder(c)))))));
}

class SheetHeader extends StatelessWidget {
  const SheetHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
    child: Text(text,
      style: const TextStyle(
        fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textMuted)),
  );
}

class _Choices<T> extends StatelessWidget {
  const _Choices({required this.selected, required this.options, required this.onSelect});
  final T selected;
  final List<(T, String)> options;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Wrap(spacing: 8, runSpacing: 4, children: [
      for (final (value, label) in options)
        ChoiceChip(
          label: Text(label),
          selected: value == selected,
          showCheckmark: false,
          selectedColor: AppColors.red,
          backgroundColor: AppColors.surfaceVariant,
          side: BorderSide.none,
          labelStyle: const TextStyle(fontSize: 12, color: Colors.white),
          onSelected: (_) => onSelect(value),
        ),
    ]),
  );
}

Future<void> showPlayerOptions(
  BuildContext context,
  PlayerEngine engine, {
  required AspectMode aspect,
  required ValueChanged<AspectMode> onAspect,
}) {
  var mode = aspect;
  final settings = PlayerSettingsStore.instance;
  final s = S.current;
  return showPlayerPanel(
    context,
    (_) => StatefulBuilder(
      builder: (context, setState) => ListenableBuilder(
        listenable: Listenable.merge([engine, settings]),
        builder: (context, _) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            SheetHeader(s.quality),
            if (engine.qualities.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(s.qualityUnavailable,
                  style: const TextStyle(fontSize: 13, color: AppColors.textDim)))
            else
              _Choices<int>(
                selected: settings.qualityHeight,
                options: [
                  (PlayerSettingsStore.qualityAuto, s.qualityAuto),
                  for (final q in engine.qualities) (q.height, q.label),
                ],
                onSelect: engine.setQuality,
              ),
            if (engine.audioTracks.length > 1) ...[
              SheetHeader(s.audioTrack),
              _Choices<String?>(
                selected: settings.audioLanguage,
                options: [
                  (null, s.audioTrackDefault),
                  for (final a in engine.audioTracks)
                    if (a.language != null) (a.language, a.label),
                ],
                onSelect: engine.setAudioLanguage,
              ),
            ],
            if (VolumeBoost.supported) ...[
              SheetHeader(s.volumeBoost),
              _Choices<int>(
                selected: settings.volumeBoost,
                options: [
                  for (final v in PlayerSettingsStore.volumeBoostOptions) (v, s.volumeBoostLabel(v)),
                ],
                onSelect: engine.setVolumeBoost,
              ),
              if (engine.boostFailed)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(s.volumeBoostFailed,
                    style: const TextStyle(fontSize: 13, color: AppColors.textDim))),
            ],
            SheetHeader(s.aspectRatio),
            _Choices<AspectMode>(
              selected: mode,
              options: [for (final m in AspectMode.values) (m, m.label)],
              onSelect: (m) {
                setState(() => mode = m);
                onAspect(m);
              },
            ),
            SheetHeader(s.doubleTapInterval),
            _Choices<int>(
              selected: settings.doubleTapIntervalSec,
              options: [
                for (final v in PlayerSettingsStore.doubleTapOptionsSec) (v, s.doubleTapSeconds(v)),
              ],
              onSelect: settings.setDoubleTapIntervalSec,
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.info_outline),
              title: Text(s.videoInfo),
              onTap: () => _showVideoInfo(context, engine),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _showVideoInfo(BuildContext context, PlayerEngine engine) {
  final s = S.current;
  final v = engine.currentVariant;
  final size = engine.controller?.value.size ?? Size.zero;
  final codecs = v?.codecs?.split(',') ?? const [];
  bool isAudio(String c) => RegExp('^(mp4a|ac-3|ec-3|opus|flac)').hasMatch(c.trim());
  final info = VideoInfo.build(
    width: v?.width.nonZero ?? size.width.round(),
    height: v?.height.nonZero ?? size.height.round(),
    codec: codecs.where((c) => !isAudio(c)).firstOrNull,
    bitrateBps: v?.bandwidth ?? 0,
    frameRateFps: v?.frameRate ?? 0,
    audioCodec: codecs.where(isAudio).firstOrNull,
    audioLanguage: PlayerSettingsStore.instance.audioLanguage ??
        engine.audioTracks.where((a) => a.isDefault).firstOrNull?.language,
    durationMs: engine.durationMs,
  );
  return showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(s.videoInfo),
      content: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
        for (final (label, value) in [
          (s.videoInfoResolution, info.resolution),
          (s.videoInfoCodec, info.codec),
          (s.videoInfoBitrate, info.bitrate),
          (s.videoInfoFrameRate, info.frameRate),
          (s.videoInfoAudio, info.audio),
          (s.videoInfoDuration, info.duration),
        ])
          Row(children: [
            Expanded(child: Text(label)),
            Text(value, style: const TextStyle(color: AppColors.text)),
          ]),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(s.back))],
    ),
  );
}

extension on int {
  int? get nonZero => this > 0 ? this : null;
}

Future<void> showSpeedDialog(BuildContext context, PlayerEngine engine) {
  final s = S.current;
  return showPlayerPanel(context, (context) => ListenableBuilder(
    listenable: engine,
    builder: (context, _) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        SheetHeader(s.playbackSpeed),
        _Choices<double>(
          selected: engine.speed,
          options: [for (final p in PlaybackSpeed.presets) (p, PlaybackSpeed.format(p))],
          onSelect: engine.setSpeed,
        ),
        SheetHeader(s.playbackSpeedCustom),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _ParsedField<double>(
            hint: s.playbackSpeedHint,
            invalid: s.playbackSpeedInvalid,
            initial: engine.speed.toStringAsFixed(2),
            keyboard: const TextInputType.numberWithOptions(decimal: true),
            parse: PlaybackSpeed.parseCustom,
            onSubmit: (v) {
              engine.setSpeed(v);
              Navigator.pop(context);
            },
          ),
        ),
      ],
    ),
  ));
}

Future<void> showJumpToTime(BuildContext context, PlayerEngine engine) {
  final s = S.current;
  return showPlayerPanel(context, (context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SheetHeader(s.jumpToTime),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: _ParsedField<int>(
          hint: s.jumpToTimeHint,
          invalid: s.jumpToTimeInvalid,
          initial: formatClock(engine.position.value),
          keyboard: TextInputType.datetime,
          parse: (raw) => JumpToTime.parse(raw, engine.durationMs),
          onSubmit: (ms) {
            engine.seekTo(ms);
            Navigator.pop(context);
          },
        ),
      ),
    ],
  ));
}

class _ParsedField<T extends Object> extends StatefulWidget {
  const _ParsedField({
    required this.hint, required this.invalid, required this.initial,
    required this.keyboard, required this.parse, required this.onSubmit,
  });
  final String hint, invalid, initial;
  final TextInputType keyboard;
  final T? Function(String) parse;
  final ValueChanged<T> onSubmit;

  @override
  State<_ParsedField<T>> createState() => _ParsedFieldState<T>();
}

class _ParsedFieldState<T extends Object> extends State<_ParsedField<T>> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);
  bool _invalid = false;

  void _submit() {
    final v = widget.parse(_text.text);
    v == null ? setState(() => _invalid = true) : widget.onSubmit(v);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      Expanded(
        child: TextField(
          controller: _text,
          autofocus: true,
          keyboardType: widget.keyboard,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9:.,]'))],
          onChanged: (_) => setState(() => _invalid = false),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: widget.hint, errorText: _invalid ? widget.invalid : null),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: FilledButton(onPressed: _submit, child: Text(S.current.apply))),
    ],
  );
}
