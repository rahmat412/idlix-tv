import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../core/repository/my_list.dart';
import '../core/repository/notifications.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/update/update_manager.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'card_row.dart';
import 'catalog_page.dart';
import 'home_page.dart';
import 'library_page.dart';
import 'notifications_page.dart';
import 'player_sheets.dart';
import 'search_page.dart';
import 'watch_parties_page.dart';

/// Navigation at the bottom, or at the side of a wide window. Tabs are built on first visit and then kept alive.
class MobileShell extends StatefulWidget {
  const MobileShell({super.key, this.pageBuilder});

  /// Replaces the pages in tests.
  final Widget Function(int)? pageBuilder;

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
    if (i == 0) {
      MyList.instance.refresh();
      Notifications.instance.refresh();
    }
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

  Widget _page(int i) => widget.pageBuilder?.call(i) ?? switch (i) {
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
    final wide = isWide(context);
    final tabs = [
      (Icons.home, s.home),
      (Icons.movie, s.movies),
      (Icons.tv, s.series),
      (Icons.search, s.search),
      (Icons.video_library, s.library),
    ];
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _select(0);
      },
      child: Scaffold(
        body: _raised(context, Row(children: [
          if (wide) _sideMenu(tabs),
          // Keyed, so that resizing the window keeps the pages.
          Expanded(
            key: const ValueKey('pages'),
            child: IndexedStack(index: _index, children: [
              for (var i = 0; i < 5; i++)
                _visited.contains(i) ? _page(i) : const SizedBox.shrink(),
            ])),
        ])),
        bottomNavigationBar: wide ? null : NavigationBar(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.red.withValues(alpha: 0.15),
          height: 68,
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: [
            for (final (icon, label) in tabs)
              NavigationDestination(
                icon: Icon(icon, color: AppColors.textDim),
                selectedIcon: Icon(icon, color: AppColors.red),
                label: label),
          ])));
  }

  /// The space on top of every page is enough below the title bar of a Mac.
  Widget _raised(BuildContext context, Widget child) {
    final media = MediaQuery.of(context);
    if (!usesMouse) return child;
    return MediaQuery(
      data: media.copyWith(
        padding: media.padding.copyWith(top: math.max(0, media.padding.top - 12))),
      child: child);
  }

  Widget _sideMenu(List<(IconData, String)> tabs) => NavigationRail(
    backgroundColor: AppColors.surface,
    indicatorColor: AppColors.red.withValues(alpha: 0.15),
    labelType: NavigationRailLabelType.all,
    selectedIconTheme: const IconThemeData(color: AppColors.red),
    unselectedIconTheme: const IconThemeData(color: AppColors.textDim),
    selectedLabelTextStyle: const TextStyle(fontSize: 12, color: Colors.white),
    unselectedLabelTextStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
    minWidth: 88,
    scrollable: true,
    trailingAtBottom: true,
    leading: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Image.asset('assets/logo.png', width: 60, semanticLabel: S.current.appName)),
    trailing: const Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Column(children: [
        WatchPartiesButton(), NotificationsButton(), AccountButton(), SettingsButton(),
      ])),
    selectedIndex: _index,
    onDestinationSelected: _select,
    destinations: [
      for (final (icon, label) in tabs)
        NavigationRailDestination(
          icon: Icon(icon), label: Text(label),
          padding: const EdgeInsets.symmetric(vertical: 4)),
    ]);
}
