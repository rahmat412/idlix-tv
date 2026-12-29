import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../features/search_start.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/filter_choices.dart';
import 'tv_widgets.dart';

/// One button per filter, and one to drop them all.
class TvFilters extends StatelessWidget {
  const TvFilters(this.start, {super.key, required this.first});
  final SearchStart start;

  /// Stays on screen, so it also takes the focus of buttons that disappear.
  final FocusNode first;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
    for (final f in TitleFilter.values)
      TvButton(
        label: start.chosen[f]?.label ?? f.label,
        icon: Icons.expand_more,
        selected: start.chosen.containsKey(f),
        focusNode: f.index == 0 ? first : null,
        onPressed: () => showDialog<void>(
          context: context, builder: (_) => _TvChoices(start, f))),
    if (start.chosen.isNotEmpty)
      TvButton(
        label: S.current.resetFilters, icon: Icons.close,
        onPressed: () {
          first.requestFocus();
          start.reset();
        }),
  ]);
}

class _TvChoices extends StatefulWidget {
  const _TvChoices(this.start, this.filter);
  final SearchStart start;
  final TitleFilter filter;

  @override
  State<_TvChoices> createState() => _TvChoicesState();
}

class _TvChoicesState extends State<_TvChoices> {
  static const _columns = 4;
  static const _rowHeight = 50.0;
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppColors.tvCard,
    child: SizedBox(
      width: 720, height: 420,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: [
          Text(widget.filter.label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Expanded(
            child: FilterChoices(widget.start, widget.filter,
              loading: const TvLoading(),
              failed: (retry) => Center(
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
                  Text(S.current.unableToConnect),
                  TvButton(
                    label: S.current.retry, icon: Icons.refresh, autofocus: true,
                    style: TvButtonStyle.primary, onPressed: retry),
                ])),
              builder: (choices) => _grid([null, ...choices]))),
        ]))));

  Widget _grid(List<FilterChoice?> choices) {
    final chosen = widget.start.chosen[widget.filter]?.value;
    final at = choices.indexWhere((c) => c?.value == chosen).clamp(0, choices.length);
    _scroll ??= ScrollController(initialScrollOffset: (at ~/ _columns) * _rowHeight);
    return TvLineTraversal(
      child: GridView.builder(
        controller: _scroll,
        scrollCacheExtent: const ScrollCacheExtent.pixels(1000),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _columns, mainAxisExtent: _rowHeight),
        itemCount: choices.length,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.all(5),
          child: TvButton(
            label: choices[i]?.label ?? S.current.filterAll,
            selected: i == at,
            autofocus: i == at,
            onPressed: () {
              Navigator.pop(context);
              widget.start.choose(widget.filter, choices[i]);
            }))));
  }
}
