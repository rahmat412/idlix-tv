import 'package:material_ui/material_ui.dart';

import '../core/util/text.dart';
import '../downloads/download_item.dart';
import '../downloads/download_manager.dart';
import '../downloads/download_store.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'player_sheets.dart';

class DownloadStateIcon extends StatelessWidget {
  const DownloadStateIcon(this.item, {super.key});
  final DownloadItem? item;

  @override
  Widget build(BuildContext context) => switch (item?.status) {
    null => const Icon(Icons.download, size: 22),
    DownloadStatus.completed => const Icon(Icons.download_done, size: 22, color: AppColors.cyan),
    DownloadStatus.failed => const Icon(Icons.error_outline, size: 22, color: AppColors.red),
    DownloadStatus.paused => const Icon(Icons.pause_circle_outline, size: 22, color: AppColors.gold),
    DownloadStatus.downloading => SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator(
        value: (item!.progressPercent / 100).clamp(0.05, 1),
        strokeWidth: 2.5, color: AppColors.red, backgroundColor: Colors.white24)),
    _ => const SizedBox.square(
      dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.red)),
  };
}

String downloadStatusText(DownloadItem i) {
  final s = S.current;
  return switch (i.status) {
    DownloadStatus.queued => s.downloadStatusQueued,
    DownloadStatus.resolving => s.downloadStatusResolving,
    DownloadStatus.downloading => s.downloadStatusDownloading(i.progressPercent, i.formattedSize),
    DownloadStatus.paused => s.downloadStatusPaused(i.progressPercent, i.formattedSize),
    DownloadStatus.completed =>
      s.downloadStatusCompleted('${i.qualityLabel} • ${i.formattedSize}'),
    DownloadStatus.failed => s.downloadStatusFailed(i.errorMessage ?? ''),
  };
}

Color downloadStatusColor(DownloadItem i) => switch (i.status) {
  DownloadStatus.completed => AppColors.cyan,
  DownloadStatus.failed => AppColors.red,
  DownloadStatus.paused => AppColors.gold,
  _ => AppColors.textMuted,
};

Future<void> showDownloadSheet(BuildContext context, String id, {required VoidCallback onPlay}) {
  final s = S.current;
  final manager = DownloadManager.instance;
  return showPlayerSheet(context, (context) => ValueListenableBuilder(
    valueListenable: DownloadStore.instance,
    builder: (context, items, _) {
      final item = items.firstWhereOrNull((i) => i.contentId == id);
      if (item == null) return const SizedBox(height: 80);
      void close() => Navigator.pop(context);
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(downloadStatusText(item),
              style: TextStyle(fontSize: 13, color: downloadStatusColor(item))),
            if (item.status != DownloadStatus.completed)
              LinearProgressIndicator(
                value: item.progressPercent / 100,
                color: AppColors.red, backgroundColor: AppColors.border),
            if (item.isPlayableOffline)
              FilledButton.icon(
                onPressed: () {
                  close();
                  onPlay();
                },
                icon: const Icon(Icons.play_arrow),
                label: Text(s.downloadPlayOffline))
            else if (item.isActive)
              FilledButton.icon(
                onPressed: () => manager.pause(id),
                icon: const Icon(Icons.pause),
                label: Text(s.downloadPause))
            else
              FilledButton.icon(
                onPressed: () => manager.resume(id),
                icon: const Icon(Icons.download),
                label: Text(s.downloadResume)),
            OutlinedButton.icon(
              onPressed: () {
                manager.remove(id);
                close();
              },
              icon: const Icon(Icons.delete_outline),
              label: Text(item.status == DownloadStatus.completed
                  ? s.downloadDelete
                  : s.downloadCancel)),
          ],
        ),
      );
    },
  ));
}
