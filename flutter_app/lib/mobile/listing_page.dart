import 'package:material_ui/material_ui.dart';

import '../features/catalog_feed.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/endless.dart';
import 'media_widgets.dart';

void openListing(BuildContext context, Listing listing) =>
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute<void>(builder: (_) => ListingPage(listing)));

/// Everything behind a row or a tile on Home.
class ListingPage extends StatefulWidget {
  const ListingPage(this.listing, {super.key});
  final Listing listing;

  @override
  State<ListingPage> createState() => _ListingPageState();
}

class _ListingPageState extends State<ListingPage> {
  late final _feed = CatalogFeed.of(widget.listing);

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.listing.title)),
    body: EndlessPosters(_feed));
}

/// A grid of posters that grows while scrolling.
class EndlessPosters extends StatelessWidget {
  const EndlessPosters(this.feed, {super.key, this.whenEmpty});
  final CatalogFeed feed;

  /// Says that finding nothing is not a failure.
  final String? whenEmpty;

  @override
  Widget build(BuildContext context) => Endless(feed, builder: (context, scroll) {
    final s = S.current;
    if (feed.items.isEmpty) {
      if (feed.loading) return const Spinner();
      return feed.error == null && whenEmpty != null
          ? MessageView(title: whenEmpty!)
          : MessageView(
              title: feed.error ?? s.failedLoadRecommendations,
              actions: [FilledButton(onPressed: feed.refresh, child: Text(s.retry))]);
    }
    return RefreshIndicator(
      color: AppColors.red,
      onRefresh: feed.refresh,
      child: PosterGrid(feed.items,
        controller: scroll,
        footer: feed.loadingMore
            ? const Padding(padding: EdgeInsets.all(16), child: Spinner())
            : null));
  });
}
