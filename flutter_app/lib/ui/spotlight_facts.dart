import 'package:material_ui/material_ui.dart';

import '../features/spotlight.dart';
import 'app_colors.dart';

/// Rating, quality, year and so on, in one line.
class SpotlightFacts extends StatelessWidget {
  const SpotlightFacts(this.shown, {super.key});
  final Spotlight shown;

  @override
  Widget build(BuildContext context) {
    final words = [?shown.note, ...shown.facts].join(' • ');
    if (shown.rating == null && shown.quality == null && words.isEmpty) {
      return const SizedBox.shrink();
    }
    return Row(spacing: 10, children: [
      if (shown.rating case final rating?) ...[
        const Icon(Icons.star, size: 15, color: AppColors.gold),
        Text('$rating / 10', style: const TextStyle(fontSize: 12)),
      ],
      if (shown.quality case final quality?)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.red, borderRadius: BorderRadius.circular(3)),
          child: Text(quality,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
      Flexible(
        child: Text(words, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted))),
    ]);
  }
}
