import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/app_colors.dart';

final _activateKeys = {
  LogicalKeyboardKey.select, LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter, LogicalKeyboardKey.gameButtonA,
};

bool isActivateKey(LogicalKeyboardKey k) => _activateKeys.contains(k);

/// Focusing anything inside brings all of [child] into view, from its top.
class TvReveal extends InheritedWidget {
  const TvReveal({super.key, required super.child});

  static BuildContext? of(BuildContext context) =>
      context.getElementForInheritedWidgetOfExactType<TvReveal>();

  @override
  bool updateShouldNotify(TvReveal oldWidget) => false;
}

/// Something the remote can focus and press.
class TvFocusable extends StatefulWidget {
  const TvFocusable({
    super.key,
    required this.builder,
    this.onPressed,
    this.autofocus = false,
    this.focusNode,
    this.onKeyEvent,
    this.semanticLabel,
    this.selected,
    this.onFocused,
  });
  final Widget Function(BuildContext context, bool focused) builder;
  final VoidCallback? onPressed, onFocused;
  final bool autofocus;
  final FocusNode? focusNode;

  /// Runs before the press handling.
  final FocusOnKeyEventCallback? onKeyEvent;
  final String? semanticLabel;
  final bool? selected;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final custom = widget.onKeyEvent?.call(node, event) ?? KeyEventResult.ignored;
    if (custom != KeyEventResult.ignored) return custom;
    if (widget.onPressed == null || !isActivateKey(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    // Held keys must not press a button that the first press just revealed.
    if (event is KeyDownEvent) widget.onPressed!();
    return KeyEventResult.handled;
  }

  void _onFocus(bool focused) {
    setState(() => _focused = focused);
    if (!focused) return;
    widget.onFocused?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      const duration = Duration(milliseconds: 180);
      final whole = TvReveal.of(context);
      if (whole == null) {
        // Reveals the item in its row and the row on the page.
        Scrollable.ensureVisible(
          context, alignment: 0.4, duration: duration, curve: Curves.easeOut);
        return;
      }
      Scrollable.maybeOf(context, axis: Axis.horizontal)?.position.ensureVisible(
        context.findRenderObject()!, alignment: 0.4, duration: duration, curve: Curves.easeOut);
      Scrollable.ensureVisible(whole, duration: duration, curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onPressed != null,
    label: widget.semanticLabel,
    selected: widget.selected,
    child: Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: _onFocus,
      onKeyEvent: _onKey,
      child: GestureDetector(
        onTap: widget.onPressed, child: widget.builder(context, _focused))));
}

/// Holds the focus while a page loads, so that early key presses don't land in
/// the drawer and the page's own autofocus still applies.
class TvLoading extends StatelessWidget {
  const TvLoading({
    super.key,
    this.child = const Center(child: CircularProgressIndicator(color: AppColors.red)),
  });
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(autofocus: true, child: child);
}

enum TvButtonStyle { primary, dark, ghost }

class TvButton extends StatelessWidget {
  const TvButton({
    super.key, required this.label, required this.onPressed, this.icon,
    this.style = TvButtonStyle.dark, this.selected = false, this.autofocus = false,
    this.focusNode, this.compact = false, this.iconOnly = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final TvButtonStyle style;
  final bool selected, autofocus, compact, iconOnly;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TvFocusable(
    onPressed: onPressed,
    autofocus: autofocus,
    focusNode: focusNode,
    semanticLabel: iconOnly ? label : null,
    selected: selected ? true : null,
    builder: (_, focused) {
      final red = selected || style == TvButtonStyle.primary;
      final (bg, fg) = focused
          ? red
                ? (AppColors.red, Colors.white)
                : (Colors.white, Colors.black)
          : red
          ? (AppColors.red, Colors.white)
          : switch (style) {
              TvButtonStyle.ghost => (Colors.transparent, AppColors.textMuted),
              _ => (AppColors.tvGray, AppColors.textMuted),
            };
      final size = compact ? 11.0 : 13.0;
      return Opacity(
        opacity: onPressed == null ? 0.5 : 1,
        child: AnimatedScale(
          scale: focused ? 1.05 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 9 : 14, vertical: compact ? 6 : 9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: focused ? Colors.white : Colors.transparent, width: 2)),
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
              if (icon != null) Icon(icon, size: size + 4, color: fg),
              if (!iconOnly)
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: size, color: fg, fontWeight: FontWeight.w600))),
            ]))));
    });
}

/// Makes [child] slightly larger while the remote is on it.
class TvGrow extends StatelessWidget {
  const TvGrow(this.focused, {super.key, required this.child});
  final bool focused;
  final Widget child;

  static const scale = 1.06;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: focused ? scale : 1,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160),
    curve: Curves.easeOut,
    // Painted once and then only resized, for slow TVs.
    child: RepaintBoundary(child: child));
}

/// Card whose border lights up when focused.
class TvCard extends StatelessWidget {
  const TvCard({
    super.key, required this.child, required this.onPressed, this.width, this.height,
    this.autofocus = false, this.focusNode, this.color = AppColors.tvCard, this.selected = false,
    this.onKeyEvent, this.grows = false, this.onFocused,
  });
  final FocusOnKeyEventCallback? onKeyEvent;
  final Widget child;
  final VoidCallback onPressed;
  final VoidCallback? onFocused;

  /// Needs some room around the card.
  final bool grows;
  final double? width, height;
  final bool autofocus, selected;
  final FocusNode? focusNode;
  final Color color;

  @override
  Widget build(BuildContext context) => TvFocusable(
    onPressed: onPressed,
    onKeyEvent: onKeyEvent,
    onFocused: onFocused,
    autofocus: autofocus,
    focusNode: focusNode,
    selected: selected ? true : null,
    builder: (_, focused) {
      final card = Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            width: 2,
            color: focused
                ? Colors.white
                : selected
                ? AppColors.red
                : Colors.transparent)),
        decoration: BoxDecoration(
          color: selected ? AppColors.red.withValues(alpha: 0.25) : color,
          borderRadius: BorderRadius.circular(8)),
        child: child);
      return grows ? TvGrow(focused, child: card) : card;
    });
}

/// Moves the focus line by line within [child]. Flutter's own search falls back
/// to anything further along in that direction, such as a scrolled-away card in
/// another row or an entry of the drawer.
class TvLineTraversal extends StatelessWidget {
  const TvLineTraversal({super.key, required this.child, this.onLeftEdge, this.focusNode});
  final Widget child;

  /// Gives access to everything focusable inside; never focused itself.
  final FocusNode? focusNode;
  final VoidCallback? onLeftEdge;

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final current = FocusManager.instance.primaryFocus;
    if (current == null || current is FocusScopeNode) return KeyEventResult.ignored;
    // Text fields move the caret first; see TvTextField.
    if (current.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    final list = _listOf(current);
    final sameList = <FocusNode, Rect>{};
    final outside = <FocusNode, Rect>{};
    for (final n in node.traversalDescendants) {
      if (n == current) continue;
      if (_listOf(n) == list) {
        sameList[n] = n.rect;
      } else if (_visiblePart(n) case final part when part.height >= 1) {
        outside[n] = part;
      }
    }
    FocusNode? find(FocusNode? Function(Map<FocusNode, Rect>, Rect, int) search, int direction) =>
        search(sameList, current.rect, direction) ??
        search(outside, _visiblePart(current), direction);
    final next = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => find(_beside, -1),
      LogicalKeyboardKey.arrowRight => find(_beside, 1),
      LogicalKeyboardKey.arrowUp => find(_onNextLine, -1),
      LogicalKeyboardKey.arrowDown => find(_onNextLine, 1),
      _ => current,
    };
    if (next == current) return KeyEventResult.ignored;
    if (next != null) {
      next.requestFocus();
    } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      onLeftEdge?.call();
    }
    return KeyEventResult.handled;
  }

  static ScrollableState? _listOf(FocusNode n) =>
      Scrollable.maybeOf(n.context!, axis: Axis.vertical);

  /// What is scrolled away from a list lies behind whatever surrounds it.
  static Rect _visiblePart(FocusNode n) {
    final rect = n.rect;
    final box = _listOf(n)?.context.findRenderObject();
    if (box is! RenderBox) return rect;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    return Rect.fromLTRB(
      rect.left, rect.top.clamp(top, bottom), rect.right, rect.bottom.clamp(top, bottom));
  }

  static FocusNode? _closest(Map<FocusNode, Rect> nodes, double Function(Rect) distance) {
    FocusNode? best;
    var bestDistance = double.infinity;
    for (final MapEntry(key: n, value: rect) in nodes.entries) {
      final d = distance(rect);
      if (d < bestDistance) {
        best = n;
        bestDistance = d;
      }
    }
    return best;
  }

  static Map<FocusNode, Rect> _where(Map<FocusNode, Rect> nodes, bool Function(Rect) test) =>
      {for (final MapEntry(:key, :value) in nodes.entries) if (test(value)) key: value};

  static FocusNode? _beside(Map<FocusNode, Rect> nodes, Rect from, int direction) => _closest(
    _where(nodes, (r) => r.bottom > from.top && r.top < from.bottom &&
        (r.center.dx - from.center.dx) * direction > 0),
    (r) => (r.center.dx - from.center.dx).abs());

  /// First the nearest line, then whatever on it is closest sideways.
  static FocusNode? _onNextLine(Map<FocusNode, Rect> nodes, Rect from, int direction) {
    final beyond = _where(nodes, (r) => direction > 0
        ? r.top >= from.bottom - 1
        : r.bottom <= from.top + 1);
    final line = beyond[_closest(beyond, (r) => (r.center.dy - from.center.dy).abs())];
    if (line == null) return null;
    double sideways(Rect r) => from.center.dx < r.left
        ? r.left - from.center.dx
        : from.center.dx > r.right
        ? from.center.dx - r.right
        : 0;
    return _closest(
      _where(beyond, (r) => r.bottom > line.top && r.top < line.bottom), sideways);
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode, canRequestFocus: false, skipTraversal: true, onKeyEvent: _onKey,
    child: child);
}

/// Text field that keeps the D-pad usable: up and down always leave it, and
/// left/right leave it at either end of the text.
class TvTextField extends StatefulWidget {
  const TvTextField({
    super.key, required this.controller, required this.hint, this.icon, this.obscure = false,
    this.autofocus = false, this.onChanged, this.onSubmitted, this.focusNode,
    this.keyboardType, this.action = TextInputAction.done, this.autofillHints, this.below,
  });
  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final bool obscure, autofocus;
  final ValueChanged<String>? onChanged, onSubmitted;
  final FocusNode? focusNode;

  /// Where down goes, instead of whatever is closest to the field's middle.
  final FocusNode? below;
  final TextInputType? keyboardType;
  final TextInputAction action;
  final Iterable<String>? autofillHints;

  @override
  State<TvTextField> createState() => _TvTextFieldState();
}

class _TvTextFieldState extends State<TvTextField> {
  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final text = widget.controller;
    final at = text.selection.extentOffset;
    final direction = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowLeft when at <= 0 => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight when at >= text.text.length => TraversalDirection.right,
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    final below = widget.below;
    if (direction == TraversalDirection.down && below?.context != null) {
      below!.requestFocus();
      return KeyEventResult.handled;
    }
    FocusManager.instance.primaryFocus?.focusInDirection(direction);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onKey,
    child: TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      obscureText: widget.obscure,
      autocorrect: !widget.obscure,
      enableSuggestions: !widget.obscure,
      keyboardType: widget.keyboardType,
      textInputAction: widget.action,
      autofillHints: widget.autofillHints,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: widget.hint,
        isDense: true,
        prefixIcon: widget.icon == null ? null : Icon(widget.icon, size: 18),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.white, width: 2)))));
}

class TvPanel extends StatelessWidget {
  const TvPanel({
    super.key, required this.title, this.detail, this.icon, this.trailing,
    this.children = const [],
  });
  final String title;
  final String? detail;
  final IconData? icon;

  /// Beside the title, for a panel that needs no more than a button.
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: AppColors.tvCard, borderRadius: BorderRadius.circular(10)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
      Row(spacing: 12, children: [
        if (icon != null) Icon(icon, color: AppColors.red, size: 22),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            if (detail != null)
              Text(detail!, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ])),
        ?trailing,
      ]),
      ...children,
    ]));
}

class TvStatus extends StatelessWidget {
  const TvStatus(this.text, {super.key, required this.ok});
  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
    Icon(ok ? Icons.check_circle : Icons.error, size: 16,
      color: ok ? AppColors.green : AppColors.red),
    Flexible(
      child: Text(text,
        style: TextStyle(fontSize: 12, color: ok ? AppColors.green : AppColors.red))),
  ]);
}

/// Modal with remote-friendly buttons; the last one is focused.
Future<T?> showTvDialog<T>(
  BuildContext context, {
  required String title,
  required String message,
  required List<(String, T)> actions,
}) => showDialog<T>(
  context: context,
  builder: (c) => AlertDialog(
    constraints: const BoxConstraints(maxWidth: 520),
    title: Text(title),
    content: Text(message, style: const TextStyle(fontSize: 13)),
    actions: [
      for (final (i, (label, value)) in actions.indexed)
        TvButton(
          label: label,
          autofocus: i == actions.length - 1,
          style: i == actions.length - 1 ? TvButtonStyle.primary : TvButtonStyle.dark,
          onPressed: () => Navigator.pop(c, value)),
    ]));
