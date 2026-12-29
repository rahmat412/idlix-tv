import 'package:material_ui/material_ui.dart';

import '../core/store/recent_searches.dart';
import '../features/catalog_feed.dart';
import '../features/search_start.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'card_row.dart';
import 'filter_sheet.dart';
import 'listing_page.dart';
import 'media_widgets.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.feed, this.start});
  final SearchFeed? feed;
  final SearchStart? start;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _feed = widget.feed ?? SearchFeed();
  late final _start = widget.start ?? SearchStart();
  final _recent = RecentSearches.instance;
  final _text = TextEditingController();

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
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([_feed, _start, _recent]),
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: TextField(
                controller: _text,
                textInputAction: TextInputAction.search,
                onChanged: _typed,
                onSubmitted: _recent.add,
                decoration: InputDecoration(
                  hintText: s.searchPlaceholder,
                  prefixIcon: const Icon(Icons.search, color: AppColors.textDim),
                  suffixIcon: _feed.query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: s.clearAll,
                          onPressed: _clear,
                          icon: const Icon(Icons.close))))),
            if (_feed.idle)
              Padding(
                padding: const EdgeInsets.only(bottom: 8), child: FilterChips(_start)),
            Expanded(child: _body(s)),
          ],
        ),
      ),
    );
  }

  Widget _body(S s) {
    if (_feed.searching) return const Spinner();
    if (_feed.error != null) return MessageView(title: _feed.error!);
    if (_feed.idle) {
      return _start.chosen.isEmpty
          ? _suggestions(s)
          : EndlessPosters(_start.titles, whenEmpty: s.noTitlesMatch);
    }
    if (_feed.results.isEmpty) return MessageView(title: s.noResultsFor(_feed.query));
    return NotificationListener<ScrollStartNotification>(
      onNotification: (_) {
        FocusScope.of(context).unfocus();
        return false;
      },
      child: PosterGrid(_feed.results, onLeave: () => _recent.add(_feed.query)));
  }

  Widget _suggestions(S s) {
    final rows = isWide(context) ? (_start.top.length / 2).ceil() : _start.top.length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (_recent.value.isNotEmpty) ...[
          _title(s.recentSearches, action: TextButton(
            onPressed: _recent.clear, child: Text(s.clearAll))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, runSpacing: 4, children: [
              for (final term in _recent.value)
                InputChip(
                  label: Text(term, style: const TextStyle(fontSize: 12)),
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.surfaceVariant),
                  deleteButtonTooltipMessage: s.delete,
                  onDeleted: () => _recent.remove(term),
                  onPressed: () => _pick(term)),
            ])),
        ],
        if (_start.top.isNotEmpty) ...[
          _title(s.topSearches),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var from = 0; from < _start.top.length; from += rows)
              Expanded(child: Column(children: [
                for (final (i, term) in _start.top.indexed.skip(from).take(rows)) _ranked(i, term),
              ])),
          ]),
        ],
      ]);
  }

  Widget _ranked(int i, String term) => ListTile(
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    leading: SizedBox(
      width: 28,
      child: Text('${i + 1}', textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 16, fontWeight: FontWeight.bold,
          color: i < 3 ? AppColors.red : AppColors.textDim))),
    title: Text(term, maxLines: 1, overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 14)),
    onTap: () => _pick(term));

  Widget _title(String text, {Widget? action}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(children: [
        Expanded(
          child: Text(text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
        ?action,
      ])));
}
