import 'dart:io';

import 'package:idlix/core/models/app_notification.dart';
import 'package:idlix/core/repository/notifications.dart';

/// The account's notifications, two pages of them, held in memory.
class FakeNotificationsApi implements NotificationsApi {
  int unreadCount = 2, counts = 0, reads = 0;
  bool failing = false;
  final asked = <String?>[];
  List<AppNotification> newest = [
    AppNotification.fromJson({
      'id': 'n1', 'type': 'system', 'readAt': null,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'data': {
        'title': 'New episode: Show', 'body': 'Season 2, Episode 1',
        'link': '/series/show/season/2/episode/1',
      },
    }),
    AppNotification.fromJson({
      'id': 'n2', 'type': 'comment_reply', 'readAt': null,
      'createdAt': '2026-01-01T10:00:00.000Z',
      'actor': {'username': 'eve', 'displayName': 'Eve'}, 'data': {'body': 'I agree'},
    }),
  ];

  void _answer() {
    if (failing) throw const SocketException('offline');
  }

  @override
  Future<int> unread() async {
    counts++;
    _answer();
    return unreadCount;
  }

  @override
  Future<NotificationPage> page({String? after}) async {
    asked.add(after);
    _answer();
    return after == null
        ? NotificationPage(items: newest, next: newest.isEmpty ? null : 'more')
        : const NotificationPage(items: [AppNotification(id: 'n3', title: 'Older news')]);
  }

  @override
  Future<void> markAllRead() async {
    _answer();
    reads++;
    unreadCount = 0;
  }
}
