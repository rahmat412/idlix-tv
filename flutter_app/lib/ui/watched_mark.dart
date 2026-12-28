import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'app_colors.dart';

/// Lies on an episode's picture: how far it was watched, or a tick at the end.
class WatchedMark extends StatelessWidget {
  const WatchedMark(this.progress, {super.key});

  /// From 0 to 1.
  final double progress;

  @override
  Widget build(BuildContext context) => switch (progress) {
    <= 0 => const SizedBox.shrink(),
    >= 1 => Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
          child: Icon(Icons.check_circle, size: 18, semanticLabel: S.current.watched)))),
    _ => Align(
      alignment: Alignment.bottomCenter,
      child: LinearProgressIndicator(
        value: progress, minHeight: 4, color: AppColors.red, backgroundColor: Colors.white24)),
  };
}
