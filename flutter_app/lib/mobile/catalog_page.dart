import 'package:material_ui/material_ui.dart';

import '../features/catalog_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'listing_page.dart';

/// Movies or series: genre chips over an endless grid.
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.series, this.feed});
  final bool series;
  final CatalogFeed? feed;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  late final _feed = widget.feed ?? CatalogFeed(series: widget.series);

  @override
  void initState() {
    super.initState();
    _feed.refresh();
  }

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: _feed,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(widget.series ? s.series : s.movies,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final (slug, label) in [(null, s.filterAll), ...catalogGenres])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: slug == _feed.genre ? Colors.white : AppColors.textMuted),
                        selected: slug == _feed.genre,
                        showCheckmark: false,
                        selectedColor: AppColors.red,
                        backgroundColor: AppColors.surface,
                        side: const BorderSide(color: AppColors.surfaceVariant),
                        onSelected: (_) => _feed.selectGenre(slug))),
                ])),
            Expanded(child: EndlessPosters(_feed)),
          ],
        ),
      ),
    );
  }
}
