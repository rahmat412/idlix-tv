import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../core/repository/my_list.dart';
import '../core/repository/notifications.dart';
import '../core/repository/watch_history_sync.dart';
import '../core/store/watch_history_store.dart';
import '../core/update/update_manager.dart';
import '../features/feed_rows.dart';
import '../features/site_home.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import 'tv_account_page.dart';
import 'tv_history_page.dart';
import 'tv_media.dart';
import 'tv_search_page.dart';
import 'tv_settings_page.dart';
import 'tv_watch_parties_page.dart';
import 'tv_widgets.dart';

enum TvTab {
  home(Icons.home), search(Icons.search), history(Icons.history), movies(Icons.movie),
  series(Icons.tv), party(Icons.groups), account(Icons.person), settings(Icons.settings);

  const TvTab(this.icon);
  final IconData icon;

  String get label => switch (this) {
    home => S.current.home,
    search => S.current.search,
    history => S.current.continueWatching,
    movies => S.current.movies,
    series => S.current.series,
    party => S.current.watchParty,
    account => S.current.account,
    settings => S.current.settings,
  };
}

/// Side drawer that widens while focused, over pages that stay alive once
/// visited.
class TvShell extends StatefulWidget {
  const TvShell({super.key, this.pageBuilder});

  /// Replaces the pages in tests.
  final Widget Function(TvTab)? pageBuilder;

  @override
  State<TvShell> createState() => _TvShellState();
}

class _TvShellState extends State<TvShell> {
  static const _narrow = 64.0, _wide = 210.0;
  final _visited = {TvTab.home};
  final _nodes = {for (final t in TvTab.values) t: FocusNode(debugLabel: 'nav ${t.name}')};
  final _pages = FocusNode(debugLabel: 'pages');

  /// Where the viewer was on the page when they opened the drawer.
  FocusNode? _leftFrom;
  TvTab _tab = TvTab.home;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    UpdateManager.instance.showPrompt.addListener(_promptUpdate);
  }

  @override
  void dispose() {
    UpdateManager.instance.showPrompt.removeListener(_promptUpdate);
    _pages.dispose();
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  /// Focus goes to the drawer entry: the page it came from is now hidden.
  void _select(TvTab t) {
    setState(() {
      _tab = t;
      _visited.add(t);
    });
    if (t == TvTab.home || t == TvTab.history) WatchHistorySync.instance.refresh();
    if (t == TvTab.home) MyList.instance.refresh();
    if (t == TvTab.account) Notifications.instance.refresh();
    _nodes[t]!.requestFocus();
  }

  Future<void> _promptUpdate() async {
    final m = UpdateManager.instance;
    final state = m.value;
    if (!m.showPrompt.value || state is! UpdateReady) return;
    m.showPrompt.value = false;
    final s = S.current;
    final install = await showTvDialog<bool>(context,
      title: s.updateDialogTitle(state.version),
      message: s.updateDialogMessage(s.appNameTv, state.version, AppInfo.version),
      actions: [(s.updateDialogLater, false), (s.updateDialogInstallNow, true)]);
    if (install == true) await m.install();
  }

  Widget _page(TvTab t) => widget.pageBuilder?.call(t) ?? switch (t) {
    TvTab.home => TvFeedPage(tvHomeRows(), site: SiteHome.load,
      history: WatchHistoryStore.instance, myList: MyList.instance),
    TvTab.search => const TvSearchPage(),
    TvTab.history => TvHistoryPage(onExplore: () => _select(TvTab.home)),
    TvTab.movies => TvFeedPage(tvMovieRows()),
    TvTab.series => TvFeedPage(tvSeriesRows()),
    TvTab.party => const TvWatchPartiesPage(),
    TvTab.account => const TvAccountPage(),
    TvTab.settings => TvSettingsPage(onOpenAccount: () => _select(TvTab.account)),
  };

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == TvTab.home,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _select(TvTab.home);
    },
    child: Scaffold(
      body: Stack(children: [
        Positioned.fill(
          left: _narrow,
          child: TvLineTraversal(
            focusNode: _pages,
            onLeftEdge: () {
              _leftFrom = FocusManager.instance.primaryFocus;
              _nodes[_tab]!.requestFocus();
            },
            child: Stack(children: [
            for (final t in TvTab.values)
              if (_visited.contains(t))
                Positioned.fill(
                  key: ValueKey(t),
                  child: Offstage(
                    offstage: t != _tab,
                    child: TickerMode(
                      enabled: t == _tab,
                      child: ExcludeFocus(excluding: t != _tab, child: _page(t))))),
          ]))),
        if (_expanded)
          const Positioned.fill(
            child: IgnorePointer(child: ColoredBox(color: Color(0x80000000)))),
        // Positioned, or the stack would shrink to the drawer's width.
        Positioned(left: 0, top: 0, bottom: 0, child: _drawer()),
      ])));

  /// Back to where the viewer was, else the page's first control.
  void _enterPage() {
    final nodes = _pages.traversalDescendants.toList();
    if (nodes.isEmpty) return;
    if (!nodes.contains(_leftFrom)) {
      _leftFrom = nodes.reduce((a, b) {
        final byLine = a.rect.top.compareTo(b.rect.top);
        return (byLine != 0 ? byLine : a.rect.left.compareTo(b.rect.left)) <= 0 ? a : b;
      });
    }
    _leftFrom!.requestFocus();
  }

  /// Only right leaves the drawer.
  KeyEventResult _onDrawerKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _enterPage();
      return KeyEventResult.handled;
    }
    final step = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowLeft => 0,
      _ => null,
    };
    if (step == null) return KeyEventResult.ignored;
    final i = TvTab.values.indexWhere((t) => _nodes[t]!.hasFocus);
    _nodes[TvTab.values[(i + step).clamp(0, TvTab.values.length - 1)]]!.requestFocus();
    return KeyEventResult.handled;
  }

  Widget _drawer() => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onDrawerKey,
    onFocusChange: (f) => setState(() => _expanded = f),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: _expanded ? _wide : _narrow,
      height: double.infinity,
      color: const Color(0xF2141414),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      // Scrolls on screens too short for every entry.
      child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          SizedBox(
            height: 34,
            child: Image.asset('assets/logo.png',
              fit: BoxFit.contain, semanticLabel: S.current.appNameTv)),
          const SizedBox(height: 6),
          for (final t in TvTab.values) _item(t),
        ])))));

  /// Notifications are read under Account.
  Widget _marked(TvTab t, Widget icon) => t != TvTab.account
      ? icon
      : ValueListenableBuilder(
          valueListenable: Notifications.instance,
          child: icon,
          builder: (_, unread, icon) => Center(
            child: Badge(
              isLabelVisible: unread > 0, backgroundColor: AppColors.red, child: icon)));

  Widget _item(TvTab t) => TvFocusable(
    focusNode: _nodes[t],
    onPressed: () => _select(t),
    semanticLabel: t.label,
    selected: t == _tab,
    builder: (_, focused) {
      final color = focused || t == _tab ? Colors.white : AppColors.textMuted;
      return Container(
        height: 42,
        decoration: BoxDecoration(
          color: focused ? AppColors.red : Colors.transparent,
          borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          SizedBox(
            width: 44,
            child: _marked(t, Icon(t.icon, size: 20,
              color: t == _tab && !focused ? AppColors.red : color))),
          // Flexible, because the drawer is still widening when this appears.
          if (_expanded)
            Flexible(
              child: Text(t.label, maxLines: 1, softWrap: false, overflow: TextOverflow.clip,
                style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600))),
        ]));
    });
}
