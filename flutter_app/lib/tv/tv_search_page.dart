import 'package:material_ui/material_ui.dart';

import '../core/store/recent_searches.dart';
import '../features/catalog_feed.dart';
import '../features/search_start.dart';
import '../l10n/strings.dart';
import '../mobile/media_widgets.dart' show Spinner;
import 'tv_filters.dart';
import 'tv_listing_page.dart';
import 'tv_media.dart';
import 'tv_widgets.dart';

class TvSearchPage extends StatefulWidget {
  const TvSearchPage({super.key, this.feed, this.start});
  final SearchFeed? feed;
  final SearchStart? start;

  @override
  State<TvSearchPage> createState() => _TvSearchPageState();
}

class _TvSearchPageState extends State<TvSearchPage> {
  late final _feed = widget.feed ?? SearchFeed();
  late final _start = widget.start ?? SearchStart();
  static const _around = EdgeInsets.fromLTRB(28, 8, 28, 28);
  final _recent = RecentSearches.instance;
  final _text = TextEditingController();
  final _firstFilter = FocusNode(debugLabel: 'first filter');
  final _firstResult = FocusNode(debugLabel: 'first result');

  @override
  void initState() {
    super.initState();
    _start.loadTop();
  }

  @override
  void dispose() {
    _feed.dispose();
    _start.dispose();
    _text.dispose();
    _firstFilter.dispose();
    _firstResult.dispose();
    super.dispose();
  }

  void _typed(String v) {
    _feed.setQuery(v);
    if (v.isEmpty) _start.loadTop();
  }

  void _clear() {
    _text.clear();
    _typed('');
  }

  void _pick(String term) {
    _text.text = term;
    _typed(term);
    _recent.add(term);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_feed, _start, _recent]),
    builder: (context, _) {
      final s = S.current;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
          child: Row(spacing: 12, children: [
            Expanded(
              child: TvTextField(
                controller: _text, hint: s.searchPlaceholderTv, icon: Icons.search,
                autofocus: true, action: TextInputAction.search, onChanged: _typed,
                onSubmitted: _recent.add,
                below: _feed.idle ? _firstFilter : _firstResult)),
            if (_feed.query.isNotEmpty)
              TvButton(
                label: s.clearAll, icon: Icons.close, iconOnly: true, onPressed: _clear),
          ])),
        if (_feed.idle)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
            child: TvFilters(_start, first: _firstFilter)),
        const SizedBox(height: 8),
        Expanded(child: _body(s)),
      ]);
    });

  Widget _body(S s) {
    if (_feed.searching) return const Spinner();
    if (_feed.error != null) return Center(child: Text(_feed.error!));
    if (_feed.idle) {
      return _start.chosen.isEmpty
          ? _suggestions(s)
          : TvEndlessPosters(_start.titles, padding: _around, whenEmpty: s.noTitlesMatch);
    }
    if (_feed.results.isEmpty) return Center(child: Text(s.noResultsFor(_feed.query)));
    return GridView.builder(
      padding: _around,
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      gridDelegate: tvPosterGrid,
      itemCount: _feed.results.length,
      itemBuilder: (_, i) => TvPosterCard(
        _feed.results[i], width: null, height: null, showType: true,
        onLeave: () => _recent.add(_feed.query),
        focusNode: i == 0 ? _firstResult : null));
  }

  Widget _suggestions(S s) => SingleChildScrollView(
    padding: _around,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: [
      if (_recent.value.isNotEmpty) ...[
        _title(s.recentSearches),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final term in _recent.value) TvButton(label: term, onPressed: () => _pick(term)),
          TvButton(
            label: s.clearAll, icon: Icons.close, style: TvButtonStyle.ghost,
            onPressed: () {
              _firstFilter.requestFocus();
              _recent.clear();
            }),
        ]),
      ],
      if (_start.top.isNotEmpty) ...[
        _title(s.topSearches),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (i, term) in _start.top.indexed)
            TvButton(label: '${i + 1}. $term', onPressed: () => _pick(term)),
        ]),
      ],
    ]));

  Widget _title(String text) =>
      Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold));
}
