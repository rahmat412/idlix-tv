import 'package:flutter/foundation.dart';

import '../core/models/watch_party.dart';
import '../core/repository/watch_parties.dart';
import '../core/store/auth_session_store.dart';

/// The rooms that can be joined.
class PartyLobby extends ChangeNotifier {
  PartyLobby({WatchPartiesApi? api}) : _api = api ?? WatchPartiesApi.instance;
  final WatchPartiesApi _api;

  /// The account's own room, that waits for it to come back.
  PartyRoom? own;
  List<PartyRoom> live = const [], scheduled = const [];
  bool loading = false, failed = false;
  String? _next;
  int _request = 0;
  bool _disposed = false;

  bool get hasMore => _next != null;
  bool get isEmpty => own == null && live.isEmpty && scheduled.isEmpty;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    final request = ++_request;
    loading = true;
    failed = false;
    notifyListeners();
    try {
      final (now, later, mine) = await (
        _api.rooms(),
        _orElse(_api.rooms(scheduled: true), const PartyRooms()),
        AuthSessionStore.instance.isAuthenticated
            ? _orElse(_api.hosted(), null)
            : Future<PartyRoom?>.value(),
      ).wait;
      if (request != _request) return;
      own = mine;
      live = [for (final r in now.rooms) if (r.id != mine?.id) r];
      scheduled = [for (final r in later.rooms) if (r.id != mine?.id) r];
      _next = now.next;
    } catch (e) {
      debugPrint('Rooms not loaded: ${e.runtimeType}');
      if (request == _request) failed = true;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMore() async {
    final after = _next;
    if (loading || after == null) return;
    final request = _request;
    loading = true;
    notifyListeners();
    try {
      final page = await _api.rooms(after: after);
      if (request != _request) return;
      final known = {own?.id, for (final r in live) r.id};
      live = [...live, for (final r in page.rooms) if (known.add(r.id)) r];
      _next = page.rooms.isEmpty ? null : page.next;
    } catch (e) {
      debugPrint('No more rooms loaded: ${e.runtimeType}');
      if (request == _request) _next = null;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> end(PartyRoom room) async {
    try {
      await _api.end(room.id);
    } catch (e) {
      debugPrint('Room not ended: ${e.runtimeType}');
      return false;
    }
    if (own?.id == room.id) own = null;
    notifyListeners();
    return true;
  }

  /// The rest of the lobby is still worth showing without [ask].
  static Future<T> _orElse<T>(Future<T> ask, T fallback) => ask.onError((e, _) {
    debugPrint('Rooms incomplete: ${e.runtimeType}');
    return fallback;
  });
}
