import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'app_colors.dart';

/// Shows the first [lines] of a long text until it is tapped.
class MoreText extends StatefulWidget {
  const MoreText(this.text, {super.key, required this.lines, required this.style});
  final String text;
  final int lines;
  final TextStyle style;

  @override
  State<MoreText> createState() => _MoreTextState();
}

class _MoreTextState extends State<MoreText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final painter = TextPainter(
      text: TextSpan(
        text: widget.text, style: DefaultTextStyle.of(context).style.merge(widget.style)),
      maxLines: widget.lines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: box.maxWidth);
    final long = painter.didExceedMaxLines;
    painter.dispose();
    if (!long) return Text(widget.text, style: widget.style);
    return GestureDetector(
      onTap: () => setState(() => _open = !_open),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        Text(widget.text,
          maxLines: _open ? null : widget.lines,
          overflow: _open ? null : TextOverflow.ellipsis,
          style: widget.style),
        Text(_open ? S.current.showLess : S.current.showMore,
          style: const TextStyle(
            fontSize: 12, color: AppColors.red, fontWeight: FontWeight.bold)),
      ]));
  });
}
