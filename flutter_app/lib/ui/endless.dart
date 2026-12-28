import 'package:material_ui/material_ui.dart';

import '../features/catalog_feed.dart';

/// Loads the next page of [feed] whenever the end of the list comes near.
class Endless extends StatefulWidget {
  const Endless(this.feed, {super.key, required this.builder});
  final CatalogFeed feed;
  final Widget Function(BuildContext context, ScrollController controller) builder;

  @override
  State<Endless> createState() => _EndlessState();
}

class _EndlessState extends State<Endless> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    widget.feed.addListener(_afterLoad);
  }

  void _maybeLoadMore() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 600) widget.feed.loadMore();
  }

  /// A tall screen may not be filled by the first page.
  void _afterLoad() {
    if (widget.feed.loading || widget.feed.loadingMore) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLoadMore();
    });
  }

  @override
  void dispose() {
    widget.feed.removeListener(_afterLoad);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.feed, builder: (context, _) => widget.builder(context, _scroll));
}
