import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../mobile/detail_controller.dart';
import 'app_colors.dart';

/// Today's place in the charts and how often people saved or shared the title.
class TitleStanding extends StatelessWidget {
  const TitleStanding(this.title, {super.key});
  final DetailController title;

  static bool hasAny(DetailController title) => title.rank != null || !title.counts.isEmpty;

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    final counts = title.counts;
    const muted = TextStyle(fontSize: 12, color: AppColors.textMuted);
    return Wrap(
      spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (title.rank case final rank?)
          Text(s.rankToday(rank, series: title.isSeries),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        for (final (icon, count, label) in [
          (Icons.bookmark_border, counts.saved, s.savedCount),
          (Icons.favorite_border, counts.favourites, s.favouriteCount),
          (Icons.share_outlined, counts.shares, s.shareCount),
        ])
          if (count > 0)
            Semantics(
              label: label(count),
              excludeSemantics: true,
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                Icon(icon, size: 15, color: AppColors.textMuted),
                Text(compactCount(count), style: muted),
              ])),
      ]);
  }
}

String compactCount(int n) {
  String short(double v, String unit) =>
      '${v.toStringAsFixed(v < 10 ? 1 : 0).replaceFirst('.0', '')}$unit';
  if (n < 1000) return '$n';
  return n < 999500 ? short(n / 1000, 'K') : short(n / 1000000, 'M');
}
