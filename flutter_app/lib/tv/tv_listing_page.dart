import 'package:material_ui/material_ui.dart';

import '../features/catalog_feed.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../ui/endless.dart';
import 'tv_media.dart';
import 'tv_widgets.dart';

void openTvListing(BuildContext context, Listing listing) =>
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute<void>(builder: (_) => TvListingPage(listing)));

/// Everything behind a row or a tile on Home.
class TvListingPage extends StatefulWidget {
  const TvListingPage(this.listing, {super.key});
  final Listing listing;

  @override
  State<TvListingPage> createState() => _TvListingPageState();
}

class _TvListingPageState extends State<TvListingPage> {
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
    body: TvLineTraversal(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
          child: Text(widget.listing.title,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
        Expanded(child: Endless(_feed, builder: _body)),
      ])));

  Widget _body(BuildContext context, ScrollController scroll) {
    final s = S.current;
    if (_feed.items.isEmpty) {
      if (_feed.loading) return const TvLoading();
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
          Text(_feed.error ?? s.failedLoadRecommendations),
          TvButton(
            label: s.retry, icon: Icons.refresh, autofocus: true,
            style: TvButtonStyle.primary, onPressed: _feed.refresh),
        ]));
    }
    return GridView.builder(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 28),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 150, mainAxisExtent: 205, crossAxisSpacing: 14, mainAxisSpacing: 14),
      itemCount: _feed.items.length,
      itemBuilder: (_, i) => TvPosterCard(
        _feed.items[i], width: null, height: null, showType: true, autofocus: i == 0));
  }
}
