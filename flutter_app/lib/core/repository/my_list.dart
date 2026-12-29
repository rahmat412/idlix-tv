import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../models/catalog.dart';
import '../store/auth_session_store.dart';
import '../store/prefs.dart';
import '../util/json.dart';
import '../util/text.dart';
import 'my_list_api.dart';

/// Why the list stayed as it was. [limit] is set when the account's list is full.
class MyListFailure {
  const MyListFailure([this.limit]);
  final int? limit;
}

/// Titles saved for later.
class MyList extends SavedTitles {
  MyList({super.api = const MyListApi(), super.now}) : super('my_list_json');

  /// Replaced in tests.
  static MyList instance = MyList();
}

class Favourites extends SavedTitles {
  Favourites({super.api = const MyListApi.favourites(), super.now}) : super('favourites_json');

  /// Replaced in tests.
  static Favourites instance = Favourites();
}

/// Titles somebody picked, newest first. A signed-in account has its own list,
/// a copy of what the server knows. Guests share the device's.
abstract class SavedTitles extends ValueNotifier<List<MediaItem>> {
  SavedTitles(this._deviceKey, {required this.api, this.now = DateTime.now}) : super(const []);

  final String _deviceKey;
  static const _maxAge = Duration(seconds: 30);

  final MyListApi api;
  final DateTime Function() now;
  final _saving = <String>{};
  AppLifecycleListener? _lifecycle;
  String? _account;
  DateTime? _refreshedAt;
  Future<void>? _refreshing;

  /// Counts changes, which make a list that was already on its way outdated.
  int _changes = 0;

  String get _key => _account == null ? _deviceKey : '${_deviceKey}_$_account';

  void start() {
    _load();
    AuthSessionStore.instance.addListener(_followAccount);
    _lifecycle = AppLifecycleListener(onResume: refresh);
    _followAccount();
  }

  @override
  void dispose() {
    AuthSessionStore.instance.removeListener(_followAccount);
    _lifecycle?.dispose();
    super.dispose();
  }

  void _followAccount() {
    final id = AuthSessionStore.instance.value?.id.orNull;
    if (id == _account) return;
    _account = id;
    _refreshedAt = null;
    _refreshing = null;
    _saving.clear();
    _load();
    unawaited(refresh());
  }

  void _load() {
    try {
      value = asList(jsonDecode(Prefs.instance.getString(_key) ?? '[]'), MediaItem.fromLibrary);
    } catch (_) {
      value = const [];
    }
  }

  void _persist() =>
      Prefs.instance.setString(_key, jsonEncode([for (final m in value) m.toLibrary()]));

  /// The server's list has no ids.
  static bool _same(MediaItem a, MediaItem b) => a.isSeries == b.isSeries && a.slug == b.slug;

  static String _name(MediaItem m) => '${m.isSeries}/${m.slug}';

  bool contains(MediaItem title) => value.any((m) => _same(m, title));

  /// Loads the account's list unless that was done moments ago.
  Future<void> refresh({bool force = false}) {
    final id = _account;
    final username = AuthSessionStore.instance.value?.username.orNull;
    final last = _refreshedAt;
    if (id == null || username == null) return Future.value();
    if (!force && last != null && now().difference(last) < _maxAge) return Future.value();
    final running = _refreshing;
    if (running != null) return running;
    late final Future<void> refreshing;
    return _refreshing = refreshing = _refresh(id, username).whenComplete(() {
      if (identical(_refreshing, refreshing)) _refreshing = null;
    });
  }

  Future<void> _refresh(String id, String username) async {
    try {
      for (var attempt = 0; attempt < 3 && id == _account; attempt++) {
        final changes = _changes;
        final items = await api.list(username);
        if (id != _account || changes != _changes || _saving.isNotEmpty) continue;
        value = List.unmodifiable(items);
        _persist();
        _refreshedAt = now();
        return;
      }
    } catch (e) {
      debugPrint('$runtimeType not loaded: ${e.runtimeType}');
    }
  }

  /// Adds or removes [title]. Shown at once, and undone when the account could
  /// not be updated; the reason is returned then.
  Future<MyListFailure?> toggle(MediaItem title) async {
    final id = _account;
    final name = _name(title);
    if (title.slug.isBlank || !_saving.add(name)) return null;
    final index = value.indexWhere((m) => _same(m, title));
    final before = index < 0 ? null : value[index];
    _put(title, before == null ? 0 : null);
    if (id == null) {
      _saving.remove(name);
      _persist();
      return null;
    }
    _changes++;
    try {
      final othersRemoved = await api.save(title, saved: before == null);
      if (id != _account) return null;
      _persist();
      if (othersRemoved) _refreshedAt = null;
      return null;
    } catch (e) {
      debugPrint('$runtimeType not changed: ${e.runtimeType}');
      if (id == _account) _put(before ?? title, before == null ? null : index);
      return MyListFailure(e is ListFullException ? e.limit : null);
    } finally {
      _changes++;
      if (id == _account) {
        _saving.remove(name);
        if (_refreshedAt == null) unawaited(refresh());
      }
    }
  }

  /// Puts [title] at [index], or takes it out for null.
  void _put(MediaItem title, int? index) {
    final items = [for (final m in value) if (!_same(m, title)) m];
    if (index != null) items.insert(index.clamp(0, items.length), title);
    value = List.unmodifiable(items);
  }
}
