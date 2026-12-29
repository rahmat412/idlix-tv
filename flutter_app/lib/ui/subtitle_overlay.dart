import 'package:material_ui/material_ui.dart';

import '../core/models/player_appearance.dart';
import '../core/player/subtitles.dart';
import '../l10n/strings.dart';
import '../playback/player_engine.dart';
import '../core/store/player_appearance_store.dart';

/// Draws cues at the viewer's chosen position, size and colours.
class SubtitleOverlay extends StatelessWidget {
  const SubtitleOverlay({
    super.key, required this.cues, required this.appearance, this.covered = 0,
  });
  final List<SubtitleCue> cues;
  final PlayerAppearance appearance;

  /// Height at the bottom that the controls take up.
  final double covered;

  static List<SubtitleCue> get sample => [
    SubtitleCue(0, 1, '${S.current.subtitlePreviewSample1}\n${S.current.subtitlePreviewSample2}'),
  ];

  @override
  Widget build(BuildContext context) {
    if (cues.isEmpty) return const SizedBox.expand();
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        final fontSize = box.maxHeight * appearance.size.fraction;
        return Stack(children: [
          for (final cue in CueRepositioner.apply(cues, appearance))
            Positioned.fill(
              child: CustomSingleChildLayout(
                delegate: _CueLayout(cue, covered),
                child: _CueText(cue.text, fontSize, appearance),
              ),
            ),
        ]);
      }),
    );
  }
}

class _CueLayout extends SingleChildLayoutDelegate {
  const _CueLayout(this.cue, this.covered);
  final PositionedCue cue;
  final double covered;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints(maxWidth: c.maxWidth * 0.94, maxHeight: c.maxHeight);

  @override
  Offset getPositionForChild(Size size, Size child) {
    double keep(double v, double max) => v.clamp(0, max < 0 ? 0 : max);
    final x = size.width * cue.x - child.width / 2;
    final y = size.height * cue.y - (cue.anchorBottom ? child.height : 0);
    return Offset(keep(x, size.width - child.width), keep(y, size.height - covered - child.height));
  }

  @override
  bool shouldRelayout(_CueLayout old) => old.cue != cue || old.covered != covered;
}

class _CueText extends StatelessWidget {
  const _CueText(this.text, this.fontSize, this.appearance);
  final String text;
  final double fontSize;
  final PlayerAppearance appearance;

  @override
  Widget build(BuildContext context) {
    Text layer(TextStyle style) => Text(
      text,
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling,
      style: style.copyWith(fontSize: fontSize, height: 1.25, fontWeight: FontWeight.w500),
    );
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (fontSize * 0.12).clamp(1.5, 6)
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color(appearance.boxColor),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: fontSize * 0.35, vertical: fontSize * 0.08),
        child: Stack(children: [
          ExcludeSemantics(child: layer(TextStyle(foreground: outline))),
          layer(TextStyle(color: Color(appearance.textColor))),
        ]),
      ),
    );
  }
}

/// The overlay wired to a running player.
class PlayerSubtitles extends StatelessWidget {
  const PlayerSubtitles(this.engine, {super.key, this.covered = 0});
  final PlayerEngine engine;
  final double covered;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([engine, engine.position, PlayerAppearanceStore.instance]),
    builder: (_, _) => TweenAnimationBuilder<double>(
      tween: Tween(end: covered),
      duration: const Duration(milliseconds: 200),
      builder: (_, covered, _) => SubtitleOverlay(
        cues: engine.cues.at(engine.position.value),
        appearance: PlayerAppearanceStore.instance.value,
        covered: covered,
      ),
    ),
  );
}
