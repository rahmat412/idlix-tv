import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/app_notification.dart';
import '../net/api_client.dart';
import '../store/auth_session_store.dart';
import '../util/json.dart';
import '../util/text.dart';

class NotificationsApi {
  const NotificationsApi();
  ApiClient get _api => ApiClient.instance;

  Future<int> unread() async =>
      asInt(asMap(_checked(await _api.get(_api.url('/api/me/signals')))['notifications'])?['unread']);

  Future<NotificationPage> page({String? after}) async =>
      NotificationPage.fromJson(_checked(await _api.get(_api.url(
        '/api/notifications', {'limit': 30, 'filter': 'all', 'cursor': ?after}))));

  Future<void> markAllRead() async =>
      _checked(await _api.post(_api.url('/api/notifications/read-all'), const {}));

  static Json _checked(ApiResponse r) =>
      r.ok ? r.json : throw HttpStatusException(r.status);
}

/// The signed-in account's notifications. The value is how many are unread.
class Notifications extends ValueNotifier<int> {
  Notifications({this.api = const NotificationsApi(), this.now = DateTime.now}) : super(0);

  /// Replaced in tests.
  static Notifications instance = Notifications();

  static const _maxAge = Duration(seconds: 30), _every = Duration(minutes: 5);

  final NotificationsApi api;
  final DateTime Function() now;
  AppLifecycleListener? _lifecycle;
  Timer? _timer;
  String? _account;
  DateTime? _refreshedAt;

  List<AppNotification> items = const [];
  bool loading = false, failed = false;

  /// Whether an empty list means that there is nothing.
  bool loaded = true;
  String? _next;
  bool get hasMore => _next != null;

  void start() {
    AuthSessionStore.instance.addListener(_followAccount);
    _lifecycle = AppLifecycleListener(onResume: _resume, onPause: () => _timer?.cancel());
    _followAccount();
  }

  @override
  void dispose() {
    AuthSessionStore.instance.removeListener(_followAccount);
    _lifecycle?.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _followAccount() {
    final id = AuthSessionStore.instance.value?.id.orNull;
    if (id == _account) return;
    _account = id;
    _refreshedAt = null;
    items = const [];
    _next = null;
    loading = failed = false;
    loaded = id == null;
    value = 0;
    notifyListeners();
    _resume();
  }

  void _resume() {
    _timer?.cancel();
    if (_account == null) return;
    _timer = Timer.periodic(_every, (_) => refresh());
    unawaited(refresh());
  }

  /// Counts what is unread, unless that was done moments ago.
  Future<void> refresh() async {
    final id = _account, last = _refreshedAt;
    if (id == null || last != null && now().difference(last) < _maxAge) return;
    _refreshedAt = now();
    try {
      final unread = await api.unread();
      if (id == _account) value = unread;
    } catch (e) {
      debugPrint('Notifications not counted: ${e.runtimeType}');
      if (id == _account) _refreshedAt = null;
    }
  }

  /// Loads the newest ones, which then count as read, as on the website.
  Future<void> open() async {
    if (_account == null) return;
    items = const [];
    _next = null;
    loading = loaded = false;
    final id = _account;
    if (!await _load() || id != _account) return;
    if (value == 0 && items.every((n) => n.read)) return;
    try {
      await api.markAllRead();
      if (id == _account) value = 0;
    } catch (e) {
      debugPrint('Notifications not marked as read: ${e.runtimeType}');
    }
  }

  Future<void> loadMore() async {
    if (hasMore) await _load();
  }

  Future<bool> _load() async {
    if (loading) return false;
    final id = _account;
    loading = true;
    failed = false;
    notifyListeners();
    try {
      final page = await api.page(after: _next);
      if (id != _account) return false;
      items = [...items, ...page.items];
      _next = page.items.isEmpty ? null : page.next;
      loaded = true;
      return true;
    } catch (e) {
      debugPrint('Notifications not loaded: ${e.runtimeType}');
      if (id == _account) failed = true;
      return false;
    } finally {
      if (id == _account) {
        loading = false;
        notifyListeners();
      }
    }
  }
}
