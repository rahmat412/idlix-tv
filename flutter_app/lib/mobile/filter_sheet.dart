import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../features/search_start.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/filter_choices.dart';
import 'media_widgets.dart';
import 'player_sheets.dart';

/// One chip per filter, and one to drop them all.
class FilterChips extends StatelessWidget {
  const FilterChips(this.start, {super.key});
  final SearchStart start;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(spacing: 8, children: [
      if (start.chosen.isNotEmpty)
        IconButton.outlined(
          tooltip: S.current.resetFilters,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: start.reset,
          icon: const Icon(Icons.close)),
      for (final f in TitleFilter.values)
        ActionChip(
          label: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
            Text(start.chosen[f]?.label ?? f.label, style: const TextStyle(fontSize: 12)),
            const Icon(Icons.expand_more, size: 16),
          ]),
          backgroundColor: start.chosen.containsKey(f) ? AppColors.red : AppColors.surface,
          side: const BorderSide(color: AppColors.surfaceVariant),
          onPressed: () {
            FocusScope.of(context).unfocus();
            _showChoices(context, start, f);
          }),
    ]));
}

Future<void> _showChoices(BuildContext context, SearchStart start, TitleFilter filter) =>
    showPlayerSheet(context, (context) {
      final chosen = start.chosen[filter]?.value;
      Widget row(FilterChoice? choice) => ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Text(choice?.label ?? S.current.filterAll, style: const TextStyle(fontSize: 14)),
        trailing: choice?.value == chosen ? const Icon(Icons.check, color: AppColors.red) : null,
        selected: choice?.value == chosen,
        selectedColor: AppColors.text,
        onTap: () {
          Navigator.pop(context);
          start.choose(filter, choice);
        });
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SheetHeader(filter.label),
        Expanded(
          child: FilterChoices(start, filter,
            loading: const Spinner(),
            failed: (retry) => MessageView(
              title: S.current.unableToConnect,
              actions: [FilledButton(onPressed: retry, child: Text(S.current.retry))]),
            builder: (choices) => ListView.builder(
              itemCount: choices.length + 1,
              itemBuilder: (_, i) => row(i == 0 ? null : choices[i - 1])))),
      ]);
    });
