import 'package:material_ui/material_ui.dart';

import '../core/models/app_notification.dart';
import '../core/repository/notifications.dart';
import '../l10n/strings.dart';
import '../mobile/detail_controller.dart' show DetailArgs;
import 'app_colors.dart';

String notificationTitle(AppNotification n) {
  if (n.title case final title?) return title;
  final s = S.current;
  final who = n.actor;
  if (who == null) return s.notification;
  final type = n.type.toLowerCase();
  if (type.contains('reply')) return s.repliedToYou(who);
  if (type.contains('mention')) return s.mentionedYou(who);
  if (type.contains('like') || type.contains('vote')) return s.likedYours(who);
  return who;
}

/// Opens the title it is about; null when it is about something else.
DetailArgs? notificationTarget(AppNotification n) => switch (n.about) {
  null => null,
  final about => DetailArgs(
    contentType: about.series ? 'series' : 'movie', slug: about.slug,
    season: about.season, episode: about.episode),
};

/// Headings such as "Yesterday", each with the notifications of that time.
List<(String, List<AppNotification>)> notificationsByDay(
  List<AppNotification> items, {DateTime? now}) {
  final s = S.current;
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final groups = <(String, List<AppNotification>)>[];
  for (final n in items) {
    final day = DateUtils.dateOnly(n.createdAt ?? DateTime(0));
    final heading = switch (today.difference(day).inHours) {
      < 12 => s.today,
      < 36 => s.yesterday,
      < 7 * 24 - 12 => s.thisWeek,
      _ => s.earlier,
    };
    if (groups.lastOrNull?.$1 != heading) groups.add((heading, []));
    groups.last.$2.add(n);
  }
  return groups;
}

/// What stands in for the list; null when there is something to list.
String? notificationsMessage(Notifications all) {
  if (all.items.isNotEmpty) return null;
  if (all.failed) return S.current.notificationsNotLoaded;
  return all.loaded ? S.current.noNotifications : null;
}

class NotificationView extends StatelessWidget {
  const NotificationView(this.notification, {super.key});
  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
      CircleAvatar(
        radius: 18,
        backgroundColor: AppColors.red.withValues(alpha: 0.15),
        child: Icon(n.actor == null ? Icons.campaign_outlined : Icons.chat_bubble_outline,
          size: 18, color: AppColors.red)),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
          Text(notificationTitle(n),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          if (n.body case final body?)
            Text(body, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          if (n.createdAt case final time?)
            Text(S.current.ago(time),
              style: const TextStyle(fontSize: 11, color: AppColors.textDim)),
        ])),
      if (!n.read)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Semantics(
            label: S.current.unread,
            child: const CircleAvatar(radius: 4, backgroundColor: AppColors.red))),
    ]);
  }
}
