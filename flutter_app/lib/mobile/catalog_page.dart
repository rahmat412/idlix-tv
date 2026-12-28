import 'package:material_ui/material_ui.dart';

import '../features/catalog_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'media_widgets.dart';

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
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _feed.addListener(_afterLoad);
    _feed.refresh();
  }

  void _maybeLoadMore() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 600) _feed.loadMore();
  }

  /// A tall screen may not be filled by the first page.
  void _afterLoad() {
    if (_feed.loading || _feed.loadingMore) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLoadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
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
            Expanded(
              child: _feed.items.isEmpty
                  ? _feed.loading
                        ? const Spinner()
                        : MessageView(
                            title: _feed.error ?? s.failedLoadRecommendations,
                            actions: [
                              FilledButton(onPressed: _feed.refresh, child: Text(s.retry)),
                            ])
                  : RefreshIndicator(
                      color: AppColors.red,
                      onRefresh: _feed.refresh,
                      child: PosterGrid(_feed.items,
                        controller: _scroll,
                        footer: _feed.loadingMore
                            ? const Padding(padding: EdgeInsets.all(16), child: Spinner())
                            : null))),
          ],
        ),
      ),
    );
  }
}
