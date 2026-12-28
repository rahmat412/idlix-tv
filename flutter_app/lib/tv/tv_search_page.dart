import 'package:material_ui/material_ui.dart';

import '../features/catalog_feed.dart';
import '../l10n/strings.dart';
import '../mobile/media_widgets.dart' show Spinner;
import '../ui/app_colors.dart';
import 'tv_media.dart';
import 'tv_widgets.dart';

class TvSearchPage extends StatefulWidget {
  const TvSearchPage({super.key, this.feed});
  final SearchFeed? feed;

  @override
  State<TvSearchPage> createState() => _TvSearchPageState();
}

class _TvSearchPageState extends State<TvSearchPage> {
  static const _quick = [
    'Batman', 'Spider-Man', 'Action', 'Korea', 'Horror', 'Comedy', 'Anime', 'Romance',
  ];
  late final _feed = widget.feed ?? SearchFeed();
  final _text = TextEditingController();
  final _firstTag = FocusNode(debugLabel: 'first tag');
  final _firstResult = FocusNode(debugLabel: 'first result');

  @override
  void dispose() {
    _feed.dispose();
    _text.dispose();
    _firstTag.dispose();
    _firstResult.dispose();
    super.dispose();
  }

  void _set(String v) {
    _text.text = v;
    _feed.setQuery(v);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _feed,
    builder: (context, _) {
      final s = S.current;
      return Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
          Row(spacing: 12, children: [
            Expanded(
              child: TvTextField(
                controller: _text, hint: s.searchPlaceholderTv, icon: Icons.search,
                autofocus: true, action: TextInputAction.search, onChanged: _feed.setQuery,
                below: _feed.query.trim().length < 2 ? _firstTag : _firstResult)),
            if (_feed.query.isNotEmpty)
              TvButton(
                label: s.clearAll, icon: Icons.close, iconOnly: true, onPressed: () => _set('')),
          ]),
          Expanded(child: _body(s)),
        ]));
    });

  Widget _body(S s) {
    if (_feed.searching) return const Spinner();
    if (_feed.error != null) return Center(child: Text(_feed.error!));
    if (_feed.query.trim().length < 2) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: [
        Text(s.popularSearches,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (i, k) in _quick.indexed)
            TvButton(
              label: k, focusNode: i == 0 ? _firstTag : null, onPressed: () => _set(k)),
        ]),
        Text(s.searchHintTv, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      ]);
    }
    if (_feed.results.isEmpty) return Center(child: Text(s.noResultsFor(_feed.query)));
    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 28),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 150, mainAxisExtent: 205, crossAxisSpacing: 14, mainAxisSpacing: 14),
      itemCount: _feed.results.length,
      itemBuilder: (_, i) => TvPosterCard(
        _feed.results[i], width: null, height: null, showType: true,
        focusNode: i == 0 ? _firstResult : null));
  }
}
