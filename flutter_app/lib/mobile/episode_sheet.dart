import 'package:material_ui/material_ui.dart';

import '../core/models/catalog.dart';
import '../core/store/watch_history_store.dart';
import '../l10n/strings.dart';
import '../playback/episode_browser.dart';
import '../ui/app_colors.dart';
import '../ui/episode_list.dart';
import '../ui/net_image.dart';
import '../ui/watched_mark.dart';
import 'player_sheets.dart';

Future<void> showEpisodes(BuildContext context, EpisodeBrowser browser) {
  browser.open();
  return showPlayerPanel(context, (context) => ListenableBuilder(
    listenable: browser,
    builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SheetHeader(S.current.episodes),
      if (browser.seasons.length > 1) _seasons(browser),
      Expanded(child: _content(context, browser)),
    ])));
}

Widget _seasons(EpisodeBrowser browser) => SeasonRow(
  browser,
  padding: const EdgeInsets.symmetric(horizontal: 20),
  button: (season, shown) => ChoiceChip(
    label: Text(season.label),
    labelStyle: const TextStyle(fontSize: 12, color: Colors.white),
    selected: shown,
    showCheckmark: false,
    selectedColor: AppColors.red,
    backgroundColor: AppColors.surfaceVariant,
    side: BorderSide.none,
    onSelected: (_) => browser.select(season.seasonNumber)));

Widget _content(BuildContext context, EpisodeBrowser browser) {
  if (browser.loading) {
    return const Center(child: CircularProgressIndicator(color: AppColors.red));
  }
  if (browser.episodes.isEmpty) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
        Text(S.current.loadingError, style: const TextStyle(color: AppColors.textMuted)),
        FilledButton(onPressed: browser.open, child: Text(S.current.retry)),
      ]));
  }
  return EpisodeList(
    browser,
    rowHeight: MediaQuery.textScalerOf(context).scale(80).clamp(80, 160),
    row: (episode, playing) => InkWell(
      onTap: () {
        Navigator.pop(context);
        browser.play(episode);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(spacing: 12, children: [
          _picture(browser, episode, playing),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Flexible(
                  child: Text('${episode.episodeNumber}. ${episode.name}',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.bold,
                      color: playing ? AppColors.red : AppColors.text))),
                if (episode.facts.isNotEmpty)
                  Text(episode.facts.join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ])),
        ]))));
}

Widget _picture(EpisodeBrowser browser, Episode episode, bool playing) => ClipRRect(
  borderRadius: BorderRadius.circular(6),
  child: SizedBox(
    width: 112, height: 63,
    child: Stack(fit: StackFit.expand, children: [
      NetImage(browser.pictureOf(episode)),
      Center(
        child: Icon(playing ? Icons.equalizer : Icons.play_circle_outline,
          color: Colors.white70)),
      WatchedMark(WatchHistoryStore.instance.progressOf(episode.id)),
    ])));
