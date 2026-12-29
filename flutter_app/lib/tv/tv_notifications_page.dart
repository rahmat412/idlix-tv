import 'package:material_ui/material_ui.dart';

import '../core/models/app_notification.dart';
import '../core/repository/notifications.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/notification_view.dart';
import 'tv_detail_page.dart';
import 'tv_widgets.dart';

class TvNotificationsPage extends StatefulWidget {
  const TvNotificationsPage({super.key});

  @override
  State<TvNotificationsPage> createState() => _TvNotificationsPageState();
}

class _TvNotificationsPageState extends State<TvNotificationsPage> {
  final _all = Notifications.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _all.open());
  }

  void _open(AppNotification n) {
    final target = notificationTarget(n);
    if (target == null) return;
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TvDetailPage(target)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TvLineTraversal(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
          child: Text(S.current.notifications,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
        Expanded(child: ListenableBuilder(listenable: _all, builder: (_, _) => _list())),
      ])));

  Widget _list() {
    final message = notificationsMessage(_all);
    if (message != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
          Text(message, style: const TextStyle(fontSize: 14, color: AppColors.textMuted)),
          TvButton(
            label: _all.failed ? S.current.retry : S.current.back, autofocus: true,
            onPressed: _all.failed ? _all.open : () => Navigator.pop(context)),
        ]));
    }
    if (_all.items.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: AppColors.red));
    }
    final rows = [
      for (final (heading, items) in notificationsByDay(_all.items)) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Text(heading,
            style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textMuted))),
        for (final n in items) _tile(n),
      ],
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
      children: [
        ...rows,
        if (_all.hasMore)
          Align(
            alignment: Alignment.centerLeft,
            child: TvButton(
              label: _all.loading ? S.current.loading : S.current.showMore,
              compact: true, onPressed: _all.loadMore)),
      ]);
  }

  /// Focusable without a title to open too, so that the remote can reach the text.
  Widget _tile(AppNotification n) => TvFocusable(
    key: ValueKey(n.id),
    autofocus: n == _all.items.first,
    onPressed: () => _open(n),
    builder: (_, focused) => Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: focused ? AppColors.tvCard : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: focused ? Colors.white : Colors.transparent, width: 2)),
      child: NotificationView(n)));
}
