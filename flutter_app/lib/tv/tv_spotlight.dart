import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../features/spotlight.dart';
import '../ui/app_colors.dart';
import '../ui/title_logo.dart';

const _change = Duration(milliseconds: 250);

/// The top of a home screen: the banner with its [buttons], or [feed]'s title
/// while the viewer is in the [rows] below, which then get more room.
class TvSpotlight extends StatefulWidget {
  const TvSpotlight({
    super.key, required this.banner, required this.feed, required this.buttons,
    required this.rows,
  });
  final Spotlight banner;
  final SpotlightFeed feed;
  final Widget buttons, rows;

  static const tall = 360.0, low = 230.0;

  @override
  State<TvSpotlight> createState() => _TvSpotlightState();
}

class _TvSpotlightState extends State<TvSpotlight> {
  final _inRows = ValueNotifier(false);

  @override
  void dispose() {
    _inRows.dispose();
    super.dispose();
  }

  void _onBanner(bool focused) {
    if (!focused) return;
    _inRows.value = false;
    widget.feed.clear();
  }

  void _onRows(bool focused) {
    if (focused) _inRows.value = true;
  }

  Widget _follow(Widget Function(Spotlight shown) builder) => ValueListenableBuilder(
    valueListenable: widget.feed,
    builder: (_, title, _) => builder(title ?? widget.banner));

  Widget _part(ValueChanged<bool> onFocus, Widget child) => Focus(
    canRequestFocus: false, skipTraversal: true, onFocusChange: onFocus, child: child);

  @override
  Widget build(BuildContext context) {
    final picture = Positioned(
      top: 0, left: 0, right: 0, height: TvSpotlight.tall,
      child: _Picture(widget.feed, widget.banner));
    final rows = _part(_onRows, widget.rows);
    final buttons = _part(_onBanner, widget.buttons);
    return ValueListenableBuilder(
      valueListenable: _inRows,
      builder: (_, inRows, _) => TweenAnimationBuilder<double>(
        tween: Tween(end: inRows ? TvSpotlight.low : TvSpotlight.tall),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : _change,
        curve: Curves.easeOut,
        child: rows,
        builder: (_, height, rows) => Stack(children: [
          picture,
          Positioned(top: height, left: 0, right: 0, bottom: 0, child: rows!),
          Positioned(
            top: 0, left: 24, right: 24, height: height,
            child: Stack(children: [
              // Hidden buttons stay in place, for the remote to come back to.
              Positioned(
                left: 0, bottom: 20,
                child: IgnorePointer(
                  ignoring: inRows,
                  child: AnimatedOpacity(
                    opacity: inRows ? 0 : 1, duration: _change, child: buttons))),
              Positioned(
                left: 0, right: 0, bottom: inRows ? 14 : 74,
                child: _follow((s) => _Words(s))),
            ])),
        ])));
  }
}

class _Words extends StatelessWidget {
  const _Words(this.shown);
  final Spotlight shown;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: _change,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.bottomLeft, children: [...previous, ?current]),
    child: SizedBox(
      key: ValueKey((shown.title, shown.note, shown.logoUrl, shown.overview)),
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          TitleLogo(shown.title, shown.logoUrl, width: 320, height: 84, fontSize: 28),
          if (shown.rating != null || shown.quality != null || _words.isNotEmpty) _line(),
          if (shown.overview case final overview?)
            Text(overview, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.textMuted)),
        ])));

  String get _words => [?shown.note, ...shown.facts].join(' • ');

  Widget _line() => Row(spacing: 10, children: [
    if (shown.rating case final rating?) ...[
      const Icon(Icons.star, size: 15, color: AppColors.gold),
      Text('$rating / 10', style: const TextStyle(fontSize: 12)),
    ],
    if (shown.quality case final quality?)
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.red, borderRadius: BorderRadius.circular(3)),
        child: Text(quality,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
    Flexible(
      child: Text(_words,
        maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: AppColors.textMuted))),
  ]);
}

/// Keeps the old picture until the new one can be shown.
class _Picture extends StatefulWidget {
  const _Picture(this.feed, this.banner);
  final SpotlightFeed feed;
  final Spotlight banner;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  String _wanted = '', _shown = '';

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_load);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(_Picture old) {
    super.didUpdateWidget(old);
    if (old.feed != widget.feed) {
      old.feed.removeListener(_load);
      widget.feed.addListener(_load);
    }
    _load();
  }

  @override
  void dispose() {
    widget.feed.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final url = (widget.feed.value ?? widget.banner).imageUrl;
    if (url == _wanted) return;
    _wanted = url;
    var failed = url.isEmpty;
    if (!failed) {
      await precacheImage(
        CachedNetworkImageProvider(url), context, onError: (_, _) => failed = true);
    }
    if (mounted && url == _wanted) setState(() => _shown = failed ? '' : url);
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: _shown.isEmpty
          ? const SizedBox.expand()
          : Image(
              key: ValueKey(_shown), image: CachedNetworkImageProvider(_shown),
              fit: BoxFit.cover, alignment: Alignment.topCenter, excludeFromSemantics: true)),
    const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xF2141414), Color(0x99141414), Colors.transparent]))),
    const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0x80141414), AppColors.tvBackground]))),
  ]);
}
