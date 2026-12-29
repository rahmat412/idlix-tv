import 'package:material_ui/material_ui.dart';

import '../core/models/app_notification.dart';
import '../core/repository/notifications.dart';
import '../core/store/auth_session_store.dart';
import '../l10n/strings.dart';
import '../ui/app_colors.dart';
import '../ui/notification_view.dart';
import '../ui/trailer.dart';
import 'detail_page.dart';

/// A bell with the number of unread notifications, for a signed-in account.
class NotificationsButton extends StatelessWidget {
  const NotificationsButton({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([AuthSessionStore.instance, Notifications.instance]),
    builder: (context, _) {
      if (!AuthSessionStore.instance.isAuthenticated) return const SizedBox.shrink();
      final unread = Notifications.instance.value;
      return IconButton(
        tooltip: S.current.notifications,
        onPressed: () => Navigator.of(context, rootNavigator: true)
            .push(MaterialPageRoute<void>(builder: (_) => const NotificationsPage())),
        icon: Badge.count(
          count: unread, isLabelVisible: unread > 0,
          backgroundColor: AppColors.red, textColor: Colors.white,
          child: const Icon(Icons.notifications)));
    });
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _all = Notifications.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _all.open());
  }

  VoidCallback? _opener(AppNotification n) {
    if (notificationTarget(n) case final target?) {
      return () => Navigator.push(context, DetailPage.route(target));
    }
    return switch (n.link) {
      null => null,
      final link => () => openOutside('$link'),
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.current.notifications)),
    body: ListenableBuilder(
      listenable: _all,
      builder: (context, _) {
        final message = notificationsMessage(_all);
        if (message != null) return _message(message);
        final rows = [
          for (final (heading, items) in notificationsByDay(_all.items)) ...[
            _heading(heading),
            for (final n in items) _tile(n),
          ],
        ];
        return RefreshIndicator(
          onRefresh: _all.open,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
            itemCount: rows.length + 1,
            itemBuilder: (_, i) => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: i < rows.length ? rows[i] : _end()))));
      }));

  Widget _message(String text) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
      const Icon(Icons.notifications_none, size: 48, color: AppColors.textDim),
      Text(text, style: const TextStyle(color: AppColors.textMuted)),
      if (_all.failed) FilledButton(onPressed: _all.open, child: Text(S.current.retry)),
    ]));

  Widget _heading(String text) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(text,
        style: const TextStyle(
          fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textMuted))));

  Widget _tile(AppNotification n) => InkWell(
    key: ValueKey(n.id),
    onTap: _opener(n),
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: NotificationView(n)));

  /// Loads the next ones by coming into view.
  Widget _end() {
    if (_all.failed) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: OutlinedButton(onPressed: _all.loadMore, child: Text(S.current.retry)));
    }
    if (_all.loaded && !_all.loading && !_all.hasMore) return const SizedBox.shrink();
    WidgetsBinding.instance.addPostFrameCallback((_) => _all.loadMore());
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator(color: AppColors.red)));
  }
}
