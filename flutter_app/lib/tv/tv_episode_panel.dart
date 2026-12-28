import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/store/watch_history_store.dart';
import '../l10n/strings.dart';
import '../mobile/media_widgets.dart' show Spinner;
import '../playback/episode_browser.dart';
import '../ui/app_colors.dart';
import '../ui/episode_list.dart';
import '../ui/net_image.dart';
import '../ui/watched_mark.dart';
import 'tv_subtitle_panel.dart' show TvSidePanel;
import 'tv_widgets.dart';

class TvEpisodePanel extends StatefulWidget {
  const TvEpisodePanel(this.browser, {super.key, required this.onPick});
  final EpisodeBrowser browser;
  final ValueChanged<Episode> onPick;

  @override
  State<TvEpisodePanel> createState() => _TvEpisodePanelState();
}

class _TvEpisodePanelState extends State<TvEpisodePanel> {
  final _seasonNodes = <int, FocusNode>{};
  EpisodeBrowser get browser => widget.browser;

  @override
  void dispose() {
    for (final node in _seasonNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// From the first episode up to its season, not to whichever is above it.
  KeyEventResult _toSeason(FocusNode _, KeyEvent e) {
    final season = _seasonNodes[browser.season];
    if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.arrowUp || season == null) {
      return KeyEventResult.ignored;
    }
    season.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => TvSidePanel(
    width: 420,
    child: TvLineTraversal(
      child: ListenableBuilder(
        listenable: browser,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(S.current.episodes,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            if (browser.seasons.length > 1) _seasons(),
            Expanded(child: _content()),
          ]))));

  Widget _seasons() => SeasonRow(
    browser,
    button: (season, shown) => TvButton(
      label: season.label, compact: true, selected: shown,
      focusNode: _seasonNodes.putIfAbsent(season.seasonNumber, FocusNode.new),
      onPressed: () => browser.select(season.seasonNumber)));

  Widget _content() {
    if (browser.loading) return const TvLoading(child: Spinner());
    if (browser.episodes.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
        TvStatus(S.current.loadingError, ok: false),
        TvButton(
          label: S.current.retry, icon: Icons.refresh, autofocus: true, onPressed: browser.open),
      ]);
    }
    final startsAtPlaying = browser.episodes.any(browser.isCurrent);
    // Rows that are scrolled away lie behind the seasons, so they search on their own.
    return TvLineTraversal(
      child: EpisodeList(
        browser,
        rowHeight: 84,
        row: (episode, playing) => EpisodeRow(
          episode, playing: playing, picture: browser.pictureOf(episode),
          autofocus: startsAtPlaying ? playing : episode == browser.episodes.first,
          onKeyEvent: episode == browser.episodes.first ? _toSeason : null,
          onPressed: () => widget.onPick(episode))));
  }
}

class EpisodeRow extends StatelessWidget {
  const EpisodeRow(
    this.episode, {
    super.key, required this.playing, required this.picture, required this.autofocus,
    required this.onPressed, this.onKeyEvent,
  });
  final FocusOnKeyEventCallback? onKeyEvent;
  final Episode episode;
  final bool playing, autofocus;
  final String? picture;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TvCard(
      selected: playing,
      autofocus: autofocus,
      onKeyEvent: onKeyEvent,
      onPressed: onPressed,
      child: Row(spacing: 12, children: [
        SizedBox(
          width: 135, height: double.infinity,
          child: Stack(fit: StackFit.expand, children: [
            NetImage(picture),
            WatchedMark(WatchHistoryStore.instance.progressOf(episode.id)),
          ])),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Flexible(
                child: Text('${episode.episodeNumber}. ${episode.name}',
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
              if (episode.facts.isNotEmpty)
                Text(episode.facts.join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
            ])),
        if (playing) const Icon(Icons.equalizer, size: 18, color: AppColors.red),
        const SizedBox.shrink(),
      ])));
}
