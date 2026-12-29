import 'package:flutter/widgets.dart';

import '../core/models/catalog.dart';
import '../features/search_start.dart';

/// Loads the values of one filter.
class FilterChoices extends StatefulWidget {
  const FilterChoices(
    this.start, this.filter, {super.key, required this.loading, required this.failed, required this.builder});
  final SearchStart start;
  final TitleFilter filter;
  final Widget loading;
  final Widget Function(VoidCallback retry) failed;
  final Widget Function(List<FilterChoice> choices) builder;

  @override
  State<FilterChoices> createState() => _FilterChoicesState();
}

class _FilterChoicesState extends State<FilterChoices> {
  late Future<List<FilterChoice>> _choices = widget.start.choices(widget.filter);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _choices,
    builder: (_, answer) {
      if (answer.connectionState != ConnectionState.done) return widget.loading;
      final choices = answer.data ?? const [];
      return choices.isEmpty
          ? widget.failed(() => setState(() {
              _choices = widget.start.choices(widget.filter);
            }))
          : widget.builder(choices);
    });
}
