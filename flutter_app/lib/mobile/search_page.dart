import 'package:material_ui/material_ui.dart';

import '../features/catalog_feed.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'media_widgets.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.feed});
  final SearchFeed? feed;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _feed = widget.feed ?? SearchFeed();
  final _text = TextEditingController();

  @override
  void dispose() {
    _feed.dispose();
    _text.dispose();
    super.dispose();
  }

  void _set(String v) {
    _text.text = v;
    _feed.setQuery(v);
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: TextField(
                controller: _text,
                textInputAction: TextInputAction.search,
                onChanged: _feed.setQuery,
                decoration: InputDecoration(
                  hintText: s.searchPlaceholder,
                  prefixIcon: const Icon(Icons.search, color: AppColors.textDim),
                  suffixIcon: _feed.query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: s.clearAll,
                          onPressed: () => _set(''),
                          icon: const Icon(Icons.close))))),
            Expanded(child: _body(s)),
          ],
        ),
      ),
    );
  }

  Widget _body(S s) {
    if (_feed.searching) return const Spinner();
    if (_feed.error != null) return MessageView(title: _feed.error!);
    if (_feed.query.trim().length < 2) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          Text(s.popularSearches,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final k in SearchFeed.popular)
              ActionChip(
                label: Text(k, style: const TextStyle(fontSize: 12)),
                backgroundColor: AppColors.surface,
                side: const BorderSide(color: AppColors.surfaceVariant),
                onPressed: () {
                  _set(k);
                  FocusScope.of(context).unfocus();
                }),
          ]),
        ]));
    }
    if (_feed.results.isEmpty) return MessageView(title: s.noResultsFor(_feed.query));
    return NotificationListener<ScrollStartNotification>(
      onNotification: (_) {
        FocusScope.of(context).unfocus();
        return false;
      },
      child: PosterGrid(_feed.results));
  }
}
