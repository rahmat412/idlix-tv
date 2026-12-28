import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../playback/episode_browser.dart';

/// One season of [browser], opened at the episode that is playing.
class EpisodeList extends StatefulWidget {
  EpisodeList(this.browser, {required this.rowHeight, required this.row})
    : super(key: ValueKey(browser.season));
  final EpisodeBrowser browser;
  final double rowHeight;
  final Widget Function(Episode episode, bool playing) row;

  @override
  State<EpisodeList> createState() => _EpisodeListState();
}

class _EpisodeListState extends State<EpisodeList> {
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  ScrollController _startAtPlaying(double height) {
    final episodes = widget.browser.episodes, row = widget.rowHeight;
    final top = episodes.indexWhere(widget.browser.isCurrent) * row - (height - row) / 2;
    return ScrollController(
      initialScrollOffset: top.clamp(0, max(0, episodes.length * row - height)));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final episodes = widget.browser.episodes;
    return ListView.builder(
      controller: _scroll ??= _startAtPlaying(box.maxHeight),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      itemExtent: widget.rowHeight,
      itemCount: episodes.length,
      itemBuilder: (_, i) => widget.row(episodes[i], widget.browser.isCurrent(episodes[i])));
  });
}

/// The seasons side by side, scrolled to the one that is shown at first.
class SeasonRow extends StatelessWidget {
  const SeasonRow(this.browser, {super.key, this.padding, required this.button});
  final EpisodeBrowser browser;
  final EdgeInsets? padding;
  final Widget Function(Season season, bool shown) button;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: padding,
    child: Row(spacing: 8, children: [
      for (final season in browser.seasons)
        _InView(
          key: ValueKey(season.seasonNumber),
          when: season.seasonNumber == browser.season,
          child: button(season, season.seasonNumber == browser.season)),
    ]));
}

class _InView extends StatefulWidget {
  const _InView({super.key, required this.when, required this.child});
  final bool when;
  final Widget child;

  @override
  State<_InView> createState() => _InViewState();
}

class _InViewState extends State<_InView> {
  @override
  void initState() {
    super.initState();
    if (!widget.when) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
