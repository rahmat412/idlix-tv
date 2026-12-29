import 'package:material_ui/material_ui.dart';

import '../core/repository/watch_history_sync.dart';
import '../core/store/watch_history_store.dart';
import '../downloads/download_item.dart';
import '../downloads/download_manager.dart';
import '../downloads/download_store.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/net_image.dart';
import 'card_row.dart';
import 'detail_controller.dart';
import 'download_widgets.dart';
import 'home_page.dart';
import 'media_widgets.dart';
import 'notifications_page.dart';

enum LibraryTab { history, downloads }

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.tab});

  /// Owned by the shell so that "open downloads" can switch it.
  final ValueNotifier<LibraryTab> tab;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _manager = DownloadManager.instance;
  final _collapsed = <String>{};

  Future<void> _confirmClear(LibraryTab tab) async {
    final s = S.current;
    final history = tab == LibraryTab.history;
    final sync = WatchHistorySync.instance;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(history ? s.clearHistoryTitle : s.downloadClearAllTitle),
        content: Text(!history
            ? s.downloadClearAllMessage
            : sync.isActive ? s.clearAccountHistoryMessage : s.clearHistoryMessage),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(s.clearAll, style: const TextStyle(color: AppColors.red))),
        ]));
    if (yes != true) return;
    if (!history) return _manager.clearAll();
    if (await sync.clear() || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.historyNotChanged)));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: ListenableBuilder(
      listenable: Listenable.merge([
        widget.tab, WatchHistoryStore.instance, DownloadStore.instance,
      ]),
      builder: (context, _) {
        final s = S.current;
        final tab = widget.tab.value;
        final downloads = DownloadStore.instance.value;
        final empty = tab == LibraryTab.history
            ? WatchHistoryStore.instance.value.isEmpty
            : downloads.isEmpty;
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: Row(children: [
              Expanded(
                child: Text(s.library,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
              if (!empty)
                IconButton(
                  tooltip: s.clearAll,
                  onPressed: () => _confirmClear(tab),
                  icon: const Icon(Icons.delete_outline)),
              if (!isWide(context)) ...const [
                NotificationsButton(), AccountButton(), SettingsButton(),
              ],
            ])),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surface, borderRadius: BorderRadius.circular(10)),
            child: Row(spacing: 6, children: [
              _tab(LibraryTab.history, Icons.history, s.tabWatchHistory),
              _tab(LibraryTab.downloads, Icons.download,
                '${s.tabOfflineDownloads}${downloads.isEmpty ? '' : ' (${downloads.length})'}'),
            ])),
          Expanded(
            child: tab == LibraryTab.history ? _history(s) : _downloads(s, downloads)),
        ]);
      },
    ),
  );

  Widget _tab(LibraryTab t, IconData icon, String label) {
    final selected = widget.tab.value == t;
    final color = selected ? Colors.white : AppColors.textMuted;
    return Expanded(
      child: Material(
        color: selected ? AppColors.red : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => widget.tab.value = t,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 6, children: [
              Icon(icon, size: 17, color: color),
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600))),
            ])))));
  }

  Widget _history(S s) {
    final items = WatchHistoryStore.instance.value;
    if (items.isEmpty) return MessageView(title: s.noHistoryTitle, detail: s.noHistoryDesc);
    return LayoutBuilder(builder: (context, box) {
      final columns = (box.maxWidth / 200).round().clamp(2, 5);
      final width = (box.maxWidth - 32 - 12 * (columns - 1)) / columns;
      return GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 16,
          mainAxisExtent: width * 9 / 16 + MediaQuery.textScalerOf(context).scale(40)),
        itemCount: items.length,
        itemBuilder: (_, i) => HistoryCard(items[i]));
    });
  }

  Widget _downloads(S s, List<DownloadItem> items) {
    if (items.isEmpty) {
      return MessageView(
        icon: Icons.download, title: s.downloadEmptyTitle, detail: s.downloadEmptyDesc);
    }
    final running = [for (final i in items) if (i.status != DownloadStatus.completed) i];
    final completed = groupCompleted(
      [for (final i in items) if (i.status == DownloadStatus.completed) i]);
    final canPause = items.any((i) => i.isActive);
    final canResume = running.any((i) => !i.isActive);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
      Text(
        s.downloadStorageSummary(
          items.length, DownloadItem.formatBytes(DownloadStore.instance.totalBytes)),
        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      const SizedBox(height: 8),
      Row(spacing: 8, children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: canPause ? _manager.pauseAll : null,
            icon: const Icon(Icons.pause, size: 18), label: Text(s.downloadPauseAll))),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: canResume ? _manager.resumeAll : null,
            icon: const Icon(Icons.play_arrow, size: 18), label: Text(s.downloadResumeAll))),
      ]),
      if (running.isNotEmpty) _header(s.downloadSectionDownloading),
      for (final i in running) _card(i),
      if (completed.isNotEmpty) _header(s.downloadSectionDownloaded),
      for (final entry in completed)
        ...switch (entry) {
          CompletedSingle(:final item) => [_card(item)],
          CompletedFolder(:final title, :final items) => [
            InkWell(
              onTap: () => setState(() =>
                  _collapsed.contains(title) ? _collapsed.remove(title) : _collapsed.add(title)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(spacing: 10, children: [
                  const Icon(Icons.folder, color: AppColors.gold),
                  Expanded(child: Text(s.downloadGroupEpisodes(title, items.length))),
                  Icon(_collapsed.contains(title)
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_up),
                ]))),
            if (!_collapsed.contains(title)) for (final i in items) _card(i),
          ],
        },
    ]);
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Row(spacing: 10, children: [
      Text(text, style: const TextStyle(
        fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textMuted)),
      const Expanded(child: Divider(color: AppColors.border)),
    ]));

  Widget _card(DownloadItem i) {
    final s = S.current;
    final done = i.status == DownloadStatus.completed;
    return Padding(
      key: ValueKey(i.contentId),
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: done ? AppColors.cyan.withValues(alpha: 0.35) : AppColors.border)),
        child: InkWell(
          onTap: () => openDetail(context, DetailArgs.download(i)),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(spacing: 10, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 104, height: 58,
                  child: Stack(fit: StackFit.expand, children: [
                    NetImage(i.posterImage),
                    const ColoredBox(color: Color(0x66000000)),
                    Center(
                      child: done
                          ? const CircleAvatar(
                              radius: 14, backgroundColor: AppColors.red,
                              child: Icon(Icons.play_arrow, size: 18, color: Colors.white))
                          : DownloadStateIcon(i)),
                  ]))),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Text(downloadStatusText(i), maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: downloadStatusColor(i))),
                    if (!done)
                      LinearProgressIndicator(
                        value: i.progressPercent / 100, minHeight: 3,
                        color: AppColors.red, backgroundColor: AppColors.border),
                  ])),
              if (!done)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: i.isActive ? s.downloadPause : s.downloadResume,
                  onPressed: () =>
                      i.isActive ? _manager.pause(i.contentId) : _manager.resume(i.contentId),
                  icon: Icon(i.isActive ? Icons.pause : Icons.download, size: 20)),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: s.downloadDelete,
                onPressed: () => _manager.remove(i.contentId),
                icon: const Icon(Icons.delete_outline, size: 20)),
            ])))));
  }
}
