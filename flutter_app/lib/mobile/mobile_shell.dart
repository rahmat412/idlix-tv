import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../core/repository/my_list.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/update/update_manager.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'catalog_page.dart';
import 'home_page.dart';
import 'library_page.dart';
import 'search_page.dart';

/// Bottom navigation. Tabs are built on first visit and then kept alive.
class MobileShell extends StatefulWidget {
  const MobileShell({super.key});

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  final _libraryTab = ValueNotifier(LibraryTab.history);
  final _visited = {0};
  int _index = 0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    UpdateManager.instance.showPrompt.addListener(_promptUpdate);
  }

  @override
  void dispose() {
    UpdateManager.instance.showPrompt.removeListener(_promptUpdate);
    _libraryTab.dispose();
    super.dispose();
  }

  void _select(int i) {
    setState(() {
      _index = i;
      _visited.add(i);
    });
    // Home and the library show the watch history.
    if (i == 0 || i == 4) WatchHistorySync.instance.refresh();
    if (i == 0) MyList.instance.refresh();
  }

  Future<void> _promptUpdate() async {
    final m = UpdateManager.instance;
    final state = m.value;
    if (!m.showPrompt.value || state is! UpdateReady) return;
    m.showPrompt.value = false;
    final s = S.current;
    final install = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.system_update, color: AppColors.red),
        title: Text(s.updateDialogTitle(state.version)),
        content: Text(s.updateDialogMessage(s.appName, state.version, AppInfo.version)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.updateDialogLater)),
          FilledButton(
            onPressed: () => Navigator.pop(c, true), child: Text(s.updateDialogInstallNow)),
        ]));
    if (install == true) await m.install();
  }

  Widget _page(int i) => switch (i) {
    0 => HomePage(onOpenDownloads: () {
      _libraryTab.value = LibraryTab.downloads;
      _select(4);
    }),
    1 => const CatalogPage(series: false),
    2 => const CatalogPage(series: true),
    3 => const SearchPage(),
    _ => LibraryPage(tab: _libraryTab),
  };

  @override
  Widget build(BuildContext context) {
    final s = S.current;
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _select(0);
      },
      child: Scaffold(
        body: IndexedStack(index: _index, children: [
          for (var i = 0; i < 5; i++) _visited.contains(i) ? _page(i) : const SizedBox.shrink(),
        ]),
        bottomNavigationBar: NavigationBar(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.red.withValues(alpha: 0.15),
          height: 68,
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: [
            for (final (icon, label) in [
              (Icons.home, s.home),
              (Icons.movie, s.movies),
              (Icons.tv, s.series),
              (Icons.search, s.search),
              (Icons.video_library, s.library),
            ])
              NavigationDestination(
                icon: Icon(icon, color: AppColors.textDim),
                selectedIcon: Icon(icon, color: AppColors.red),
                label: label),
          ])));
  }
}
