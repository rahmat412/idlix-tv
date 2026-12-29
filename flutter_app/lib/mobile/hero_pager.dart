import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/repository/my_list.dart';
import '../core/util/text.dart';
import '../l10n/strings.dart';
import '../playback/head_start.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import '../ui/placeholders.dart';
import '../ui/title_logo.dart';
import 'detail_controller.dart';
import 'media_widgets.dart';

const _wideFrom = 700.0;

double _heroHeight(double width, double screen) => width >= _wideFrom
    ? (width * 9 / 16).clamp(360.0, (screen * 0.72).clamp(360.0, 900.0))
    : (screen * 0.62).clamp(400.0, 560.0);

/// Takes the banner's place while it loads.
class HeroPlaceholder extends StatelessWidget {
  const HeroPlaceholder({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final wide = box.maxWidth >= _wideFrom;
    return Semantics(
      label: S.current.loading,
      child: SizedBox(
        height: _heroHeight(box.maxWidth, MediaQuery.sizeOf(context).height),
        child: Pulse(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                stops: [0, 0.5, 1],
                colors: [AppColors.surface, AppColors.surface, AppColors.background])),
            padding: wide
                ? const EdgeInsets.fromLTRB(56, 0, 56, 40)
                : const EdgeInsets.fromLTRB(16, 0, 16, 36),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              spacing: 16,
              children: [
                Bone(width: wide ? 360 : 220, height: wide ? 90 : 60),
                Bone(width: wide ? 440 : 160, height: 12),
                if (wide) const Bone(width: 400, height: 12),
                const Bone(width: 110, height: 40),
              ])))));
  });
}

/// The large banner on Home. Swiped on phones, with arrows on wide windows.
class HeroPager extends StatefulWidget {
  const HeroPager(this.items, {super.key});
  final List<MediaItem> items;

  @override
  State<HeroPager> createState() => _HeroPagerState();
}

class _HeroPagerState extends State<HeroPager> {
  final _pages = PageController();
  int _page = 0;
  Timer? _rest;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  /// For the title the viewer looks at, not those they swipe past.
  void _prepare() {
    _rest?.cancel();
    _rest = Timer(const Duration(seconds: 1), () => HeadStart.title(widget.items[_page]));
  }

  @override
  void didUpdateWidget(HeroPager old) {
    super.didUpdateWidget(old);
    // A refresh can return fewer titles than the page being shown.
    _page = _page.clamp(0, widget.items.length - 1);
  }

  @override
  void dispose() {
    _rest?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _go(int step) => _pages.animateToPage(_page + step,
    duration: const Duration(milliseconds: 300), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final wide = box.maxWidth >= _wideFrom;
    return SizedBox(
      height: _heroHeight(box.maxWidth, MediaQuery.sizeOf(context).height),
      child: Stack(children: [
        PageView.builder(
          controller: _pages,
          itemCount: widget.items.length,
          onPageChanged: (p) {
            setState(() => _page = p);
            _prepare();
          },
          itemBuilder: (_, i) => _slide(widget.items[i], wide)),
        if (wide) ...[
          if (_page > 0) _arrow(Icons.chevron_left, Alignment.centerLeft, -1),
          if (_page < widget.items.length - 1)
            _arrow(Icons.chevron_right, Alignment.centerRight, 1),
        ],
        if (widget.items.length > 1)
          Positioned(
            bottom: 8, left: 0, right: 0,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 6, children: [
              for (var i = 0; i < widget.items.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: i == _page ? 16 : 6, height: 6,
                  decoration: BoxDecoration(
                    color: i == _page ? AppColors.red : Colors.white38,
                    borderRadius: BorderRadius.circular(3))),
            ])),
      ]));
  });

  Widget _arrow(IconData icon, Alignment side, int step) => Align(
    alignment: side,
    child: IconButton(
      tooltip: step < 0 ? S.current.previous : S.current.next,
      iconSize: 40, onPressed: () => _go(step), icon: Icon(icon)));

  Widget _slide(MediaItem m, bool wide) => GestureDetector(
    onTap: () => openDetail(context, DetailArgs.media(m)),
    child: Stack(fit: StackFit.expand, children: [
      // Short of the shade, or its last line would show through.
      Positioned.fill(
        bottom: 1,
        child: NetImage(m.backdropUrl.orNull ?? m.posterUrl,
          alignment: wide ? Alignment.topCenter : Alignment.center)),
      if (wide)
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              stops: [0, 0.65], colors: [Color(0xD90E0E12), Colors.transparent]))),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            stops: [0, 0.2, 0.5, 0.85, 1],
            colors: [
              Color(0x800E0E12), Colors.transparent, Colors.transparent,
              Color(0xD90E0E12), AppColors.background,
            ]))),
      if (wide)
        Positioned(left: 56, bottom: 40, width: 480, child: _wideDetails(m))
      else
        Positioned(left: 16, right: 16, bottom: 28, child: _details(m)),
    ]));

  String _genres(MediaItem m) => m.genres.take(4).map((g) => g.name).join(' • ');

  Widget _details(MediaItem m) => Column(spacing: 12, children: [
    TitleLogo(m.title, m.logoUrl, width: 260, height: 90, fontSize: 24, alignment: Alignment.bottomCenter),
    if (m.genres.isNotEmpty)
      Text(_genres(m), maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
    Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 12, children: [
      Expanded(child: _listed(m, (listed) => _iconAction(
        listed ? Icons.check : Icons.add,
        listed ? S.current.inMyList : S.current.myList,
        () => toggleSaved(context, MyList.instance, m)))),
      _play(m),
      Expanded(child: _iconAction(Icons.info_outline, S.current.info,
        () => openDetail(context, DetailArgs.media(m)))),
    ]),
  ]);

  Widget _wideDetails(MediaItem m) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: [
        TitleLogo(m.title, m.logoUrl, width: 360, height: 130, fontSize: 34),
        Text([if (m.year.isNotEmpty) m.year, if (m.genres.isNotEmpty) _genres(m)].join('  •  '),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
        if (m.overview.isNotBlank)
          Text(m.overview!, maxLines: 3, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, height: 1.45)),
        Wrap(spacing: 12, runSpacing: 8, children: [
          _play(m),
          _listed(m, (listed) => OutlinedButton.icon(
            onPressed: () => toggleSaved(context, MyList.instance, m),
            icon: Icon(listed ? Icons.check : Icons.add),
            label: Text(listed ? S.current.inMyList : S.current.myList))),
          OutlinedButton.icon(
            onPressed: () => openDetail(context, DetailArgs.media(m)),
            icon: const Icon(Icons.info_outline), label: Text(S.current.moreInfo)),
        ]),
      ]);

  Widget _listed(MediaItem m, Widget Function(bool) builder) => ValueListenableBuilder(
    valueListenable: MyList.instance,
    builder: (_, _, _) => builder(MyList.instance.contains(m)));

  Widget _play(MediaItem m) => FilledButton.icon(
    onPressed: () => openDetail(context, DetailArgs.media(m, autoPlay: true)),
    icon: const Icon(Icons.play_arrow), label: Text(S.current.play));

  Widget _iconAction(IconData icon, String label, VoidCallback onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(spacing: 2, children: [
        Icon(icon),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
      ])));
}
