import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/repository/my_list.dart';
import '../core/util/text.dart';
import '../features/spotlight.dart';
import '../l10n/strings.dart';
import '../playback/head_start.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/saved_titles_look.dart';
import '../ui/spotlight_facts.dart';
import '../ui/title_logo.dart';
import 'detail_controller.dart';
import 'media_widgets.dart';

/// Tells more about [item] while a mouse rests on [child].
class HoverPreview extends StatefulWidget {
  const HoverPreview(this.item, {super.key, required this.onOpen, required this.child});
  final MediaItem item;
  final void Function(DetailArgs) onOpen;
  final Widget child;

  static const rest = Duration(milliseconds: 500);

  /// One for all, as only one preview is open at a time. Tests replace it.
  static SpotlightFeed feed = SpotlightFeed(rest: rest);

  @override
  State<HoverPreview> createState() => _HoverPreviewState();
}

class _HoverPreviewState extends State<HoverPreview> {
  static _HoverPreviewState? _current;

  final _portal = OverlayPortalController();
  SpotlightFeed? _feed;
  List<ScrollPosition> _scrolls = const [];
  bool _onCard = false, _onPreview = false;
  Rect _card = Rect.zero, _room = Rect.zero;

  /// Follows the mouse, not the page: scrolling under a resting mouse opens nothing.
  void _moved() {
    _onCard = true;
    if (_current == this || (_current?._onPreview ?? false)) return;
    _current?._close();
    _current = this;
    _scrolls = [
      for (final axis in Axis.values) ?Scrollable.maybeOf(context, axis: axis)?.position,
    ];
    for (final s in _scrolls) {
      s.addListener(_close);
    }
    _feed = HoverPreview.feed..addListener(_ready)..show(Spotlight.title(widget.item));
  }

  void _ready() {
    if (_feed?.value == null || _portal.isShowing) return;
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    Rect place(BuildContext c) {
      final box = c.findRenderObject()! as RenderBox;
      return box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    }
    _card = place(context);
    final row = Scrollable.maybeOf(context, axis: Axis.horizontal);
    final window = Offset.zero & overlay.size;
    // Leaves the row's arrows free.
    _room = row == null
        ? window.deflate(8)
        : place(row.context).deflate(52).intersect(window);
    _room = Rect.fromLTRB(_room.left, 8, _room.right, window.bottom - 8);
    _portal.show();
    unawaited(HeadStart.title(widget.item));
  }

  void _left() {
    if (!_onCard && !_onPreview) _close();
  }

  void _letGo() {
    _current = null;
    _feed?.removeListener(_ready);
    for (final s in _scrolls) {
      s.removeListener(_close);
    }
    _onPreview = false;
  }

  void _close() {
    if (_current != this) return;
    _letGo();
    if (_portal.isShowing) _portal.hide();
    _feed?.clear();
  }

  void _open({bool play = false}) {
    _close();
    widget.onOpen(DetailArgs.media(widget.item, autoPlay: play));
  }

  @override
  void dispose() {
    if (_current == this) {
      _letGo();
      _feed?.clear();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onHover: (_) => _moved(),
    onExit: (_) {
      _onCard = false;
      _left();
    },
    child: OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (_) => _PassOn(
        child: CustomSingleChildLayout(
          delegate: _Over(_card, _room),
          child: MouseRegion(
            onEnter: (_) => _onPreview = true,
            onExit: (_) {
              _onPreview = false;
              _left();
            },
            child: ValueListenableBuilder(
              valueListenable: _feed!,
              builder: (_, shown, _) => shown == null
                  ? const SizedBox.shrink()
                  : _Preview(widget.item, shown, onOpen: _open))))),
      child: widget.child));
}

/// Centered on the card, but inside [room].
class _Over extends SingleChildLayoutDelegate {
  const _Over(this.card, this.room);
  final Rect card, room;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: math.max(320, card.width), maxHeight: constraints.maxHeight);

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
    (card.center.dx - child.width / 2)
        .clamp(room.left, math.max(room.left, room.right - child.width)),
    (card.center.dy - child.height / 2)
        .clamp(room.top, math.max(room.top, room.bottom - child.height)));

  @override
  bool shouldRelayout(_Over old) => old.card != card || old.room != room;
}

/// Lets the page below scroll while the mouse is on the preview.
class _PassOn extends SingleChildRenderObjectWidget {
  const _PassOn({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPassOn();
}

class _RenderPassOn extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    super.hitTest(result, position: position);
    return false;
  }
}

class _Preview extends StatelessWidget {
  const _Preview(this.item, this.shown, {required this.onOpen});
  final MediaItem item;
  final Spotlight shown;
  final void Function({bool play}) onOpen;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160),
    curve: Curves.easeOut,
    builder: (_, t, child) => Opacity(
      opacity: t, child: Transform.scale(scale: 0.92 + 0.08 * t, child: child)),
    child: Material(
      color: AppColors.surface,
      elevation: 16,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border)),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onOpen,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(fit: StackFit.expand, children: [
                NetImage(shown.imageUrl.orNull ?? item.posterUrl),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter,
                      stops: [0.35, 1], colors: [Colors.transparent, AppColors.surface]))),
                Positioned(
                  left: 14, right: 14, bottom: 6,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    heightFactor: 1,
                    child: TitleLogo(shown.title, shown.logoUrl,
                      width: 180, height: 56, fontSize: 18))),
              ])),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  _buttons(context),
                  SpotlightFacts(shown),
                  if (shown.overview case final overview?)
                    Text(overview, maxLines: 3, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12, height: 1.4, color: AppColors.textMuted)),
                ])),
          ]))));

  Widget _buttons(BuildContext context) {
    final s = S.current;
    return Row(spacing: 8, children: [
      Expanded(
        child: FilledButton.icon(
          onPressed: () => onOpen(play: true),
          icon: const Icon(Icons.play_arrow),
          label: Text(s.play, maxLines: 1, overflow: TextOverflow.ellipsis))),
      for (final list in [MyList.instance, Favourites.instance])
        ValueListenableBuilder(
          valueListenable: list,
          builder: (_, _, _) {
            final saved = list.contains(item);
            return IconButton.outlined(
              tooltip: list.label(saved: saved),
              onPressed: () => toggleSaved(context, list, item),
              icon: Icon(list.icon(saved: saved)));
          }),
      IconButton.outlined(
        tooltip: s.moreInfo, onPressed: onOpen, icon: const Icon(Icons.info_outline)),
    ]);
  }
}
