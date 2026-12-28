import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// A large number, partly behind the poster [child] that it belongs to.
class Ranked extends StatelessWidget {
  const Ranked(this.rank, {super.key, required this.posterHeight, required this.child});
  final int rank;
  final double posterHeight;
  final Widget child;

  double get _fontSize => posterHeight * 0.8;

  Widget _number(TextStyle style) => Text('$rank',
    textScaler: TextScaler.noScaling, softWrap: false, overflow: TextOverflow.visible,
    style: style.copyWith(
      fontSize: _fontSize, height: 1, letterSpacing: -10, fontWeight: FontWeight.w900));

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: posterHeight * (rank < 10 ? 0.36 : 0.7), height: posterHeight,
        child: Stack(clipBehavior: Clip.none, children: [
          for (final (i, style) in [
            TextStyle(foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5
              ..color = AppColors.textDim),
            // On top, as the shapes a digit is made of can overlap.
            TextStyle(color: Theme.of(context).scaffoldBackgroundColor),
          ].indexed)
            Positioned(
              left: 0,
              // Digits have empty space below them.
              bottom: _fontSize * -0.13,
              child: ExcludeSemantics(excluding: i > 0, child: _number(style))),
        ])),
      child,
    ]);
}
