import 'package:material_ui/material_ui.dart';

import '../core/repository/watch_history_sync.dart';
import '../core/store/watch_history_store.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'tv_media.dart';
import 'tv_widgets.dart';

class TvHistoryPage extends StatelessWidget {
  const TvHistoryPage({super.key, required this.onExplore});
  final VoidCallback onExplore;

  static Future<void> _explainFailure(BuildContext context, Future<bool> change) async {
    if (await change || !context.mounted) return;
    final s = S.current;
    await showTvDialog<void>(context,
      title: s.historyNotChangedTitle, message: s.historyNotChanged,
      actions: [(s.back, null)]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: WatchHistoryStore.instance,
    builder: (context, _) {
      final s = S.current;
      final sync = WatchHistorySync.instance;
      final items = WatchHistoryStore.instance.unfinished;
      if (items.isEmpty) {
        return Center(
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
            const Icon(Icons.history, size: 56, color: AppColors.textMuted),
            Text(s.noHistoryTitle,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text(s.noHistoryDesc,
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
            TvButton(
              label: s.exploreHome, icon: Icons.home,
              style: TvButtonStyle.primary, onPressed: onExplore),
          ]));
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 20, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.continueWatching,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                Text(s.continueWatchingCount(items.length),
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ])),
            TvButton(
              label: s.clearAll, icon: Icons.delete_sweep,
              onPressed: () async {
                final yes = await showTvDialog<bool>(context,
                  title: s.clearHistoryTitle,
                  message: sync.isActive ? s.clearAccountHistoryMessage : s.clearHistoryMessage,
                  actions: [(s.clearAll, true), (s.cancel, false)]);
                if (yes != true || !context.mounted) return;
                await _explainFailure(context, sync.clear());
              }),
          ]),
          Wrap(spacing: 18, runSpacing: 22, children: [
            for (final i in items)
              Column(
                key: ValueKey(i.contentId),
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  TvHistoryCard(i),
                  Row(spacing: 8, children: [
                    TvButton(
                      label: s.play, icon: Icons.play_arrow, compact: true,
                      style: TvButtonStyle.primary,
                      onPressed: () => openTvPlayer(context, historyTarget(i))),
                    TvButton(
                      label: s.delete, icon: Icons.delete, compact: true,
                      onPressed: () => _explainFailure(context, sync.remove(i))),
                  ]),
                ]),
          ]),
        ]));
    });
}
