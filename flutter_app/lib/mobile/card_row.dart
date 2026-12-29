import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';

/// Computers and large tablets: a side menu, and cards that fill the row.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 700;

/// Space beside the rows on Home, level with the banner's text.
double homeMargin(BuildContext context) => isWide(context) ? 56 : 16;

/// Cards side by side. On a wide window they are sized so that whole cards fill
/// the row, and a mouse gets arrows, as most wheels only scroll up and down.
class CardRow extends StatefulWidget {
  const CardRow({
    super.key, required this.count, required this.width, required this.wideWidth,
    required this.height, required this.builder, this.margin = 16,
  });
  final int count;
  final double margin;

  /// Of a card: exactly on a phone, and roughly on a wide window.
  final double width, wideWidth;
  final double Function(double width) height;
  final Widget Function(int index, double width) builder;

  static const gap = 12.0;

  @override
  State<CardRow> createState() => _CardRowState();
}

class _CardRowState extends State<CardRow> {
  final _scroll = ScrollController();
  bool _pointed = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _turn(int direction) {
    final p = _scroll.position;
    final page = p.viewportDimension - 2 * widget.margin + CardRow.gap;
    _scroll.animateTo(
      (p.pixels + direction * page).clamp(0, p.maxScrollExtent),
      duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
  }

  double _cardWidth(double row) {
    if (!isWide(context)) return widget.width;
    final room = row - 2 * widget.margin + CardRow.gap;
    final cards = (room / (widget.wideWidth + CardRow.gap)).round().clamp(2, 40);
    return room / cards - CardRow.gap;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final width = _cardWidth(box.maxWidth);
    return MouseRegion(
      onEnter: (_) => setState(() => _pointed = true),
      onExit: (_) => setState(() => _pointed = false),
      child: SizedBox(
        height: widget.height(width),
        child: Stack(children: [
          ListView.separated(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: widget.margin),
            itemCount: widget.count,
            separatorBuilder: (_, _) => const SizedBox(width: CardRow.gap),
            itemBuilder: (_, i) => widget.builder(i, width)),
          if (_pointed)
            ListenableBuilder(
              listenable: _scroll,
              builder: (_, _) => Stack(children: [
                if (_scroll.position.extentBefore > 1)
                  _arrow(Icons.chevron_left, Alignment.centerLeft, -1),
                if (_scroll.position.extentAfter > 1)
                  _arrow(Icons.chevron_right, Alignment.centerRight, 1),
              ])),
        ])));
  });

  Widget _arrow(IconData icon, Alignment side, int direction) => Align(
    alignment: side,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: IconButton.filled(
        style: IconButton.styleFrom(
          backgroundColor: Colors.black87, foregroundColor: Colors.white),
        tooltip: direction < 0 ? S.current.previous : S.current.next,
        onPressed: () => _turn(direction), icon: Icon(icon, size: 30))));
}
