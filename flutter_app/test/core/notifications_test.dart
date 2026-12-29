import 'package:flutter_test/flutter_test.dart';
import 'package:idlix/core/models/app_notification.dart';
import 'package:idlix/core/models/auth.dart';
import 'package:idlix/core/repository/notifications.dart';
import 'package:idlix/core/store/auth_session_store.dart';
import 'package:idlix/l10n/strings.dart';
import 'package:idlix/ui/notification_view.dart';

import '../fake_notifications_api.dart';
import '../support.dart';

AppNotification _to(String? link) => AppNotification.fromJson({'data': {'link': link}});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetStores);

  test('links open titles of the website and nothing else', () {
    expect(_to('/movie/dune-2021').about, (series: false, slug: 'dune-2021', season: null, episode: null));
    expect(_to('/series/show/season/3/episode/1').about,
      (series: true, slug: 'show', season: 3, episode: 1));
    expect(_to('https://z2.idlixku.com/series/show').about?.slug, 'show');
    expect((_to('/awards').about, _to('/awards').link?.path), (null, '/awards'));
    for (final bad in ['https://example.com/movie/x', '//example.com/movie/x', 'javascript:alert(1)', '::', null]) {
      expect(_to(bad).link, null, reason: '$bad');
    }
  });

  test('groups by day', () {
    final now = DateTime(2026, 12, 29, 0, 30);
    AppNotification at(DateTime? t) => AppNotification(createdAt: t);
    final s = S.current;
    final groups = notificationsByDay(now: now, [
      at(DateTime(2026, 12, 29, 0, 10)), at(DateTime(2026, 12, 28, 23, 50)), at(DateTime(2026, 12, 28, 1)),
      at(DateTime(2026, 12, 23, 1)), at(DateTime(2026, 12, 22, 23)), at(null),
    ]);
    expect([for (final (h, l) in groups) (h, l.length)],
      [(s.today, 1), (s.yesterday, 2), (s.thisWeek, 1), (s.earlier, 2)]);
  });

  test('names who answered when the website sends no title', () {
    final s = S.current;
    expect(notificationTitle(const AppNotification(type: 'comment_reply', actor: 'Eve')), s.repliedToYou('Eve'));
    expect(notificationTitle(const AppNotification(type: 'something_new', actor: 'Eve')), 'Eve');
    expect(notificationTitle(const AppNotification(type: 'something_new')), s.notification);
  });

  group('an account', () {
    late FakeNotificationsApi api;
    late Notifications all;
    var time = DateTime(2026);
    final session = AuthSessionStore.instance;

    setUp(() async {
      api = FakeNotificationsApi();
      all = Notifications(api: api, now: () => time)..start();
      session.setAuthenticated(const IdlixUser(id: 'u', username: 'u'));
      await pumpEventQueue();
      addTearDown(() {
        session.setGuest();
        all.dispose();
      });
    });

    test('is counted at once and then now and then, a guest never', () async {
      expect((all.value, api.counts), (2, 1));
      await all.refresh();
      expect(api.counts, 1);
      time = time.add(const Duration(minutes: 1));
      await all.refresh();
      expect(api.counts, 2);
      session.setGuest();
      expect(all.value, 0);
      await all.refresh();
      await all.open();
      expect((api.counts, api.asked.length), (2, 0));
    });

    test('has everything read once the list was opened', () async {
      await all.open();
      expect((all.items.length, all.items.first.read, all.value, api.reads), (2, false, 0, 1));
      await all.loadMore();
      await all.loadMore();
      expect(api.asked, [null, 'more']);
      expect((all.items.last.title, all.hasMore), ('Older news', false));
    });

    test('keeps them unread when the list did not load', () async {
      api.failing = true;
      await all.open();
      expect((all.failed, all.value, api.reads), (true, 2, 0));
      api.failing = false;
      await all.open();
      expect((all.failed, all.value, all.items.length), (false, 0, 2));
    });

    test('that signs out meanwhile gets nothing of the old list', () async {
      final opening = all.open();
      session.setGuest();
      await opening;
      expect((all.items.length, all.value, all.loading, api.reads), (0, 0, false, 0));
    });
  });
}
