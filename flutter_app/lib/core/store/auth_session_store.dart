import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/auth.dart';
import '../util/json.dart';
import 'prefs.dart';

/// The signed-in user, or null for a guest.
class AuthSessionStore extends ValueNotifier<IdlixUser?> {
  AuthSessionStore._() : super(null);
  static final instance = AuthSessionStore._();
  static const _key = 'cached_user_json';

  bool get isAuthenticated => value != null;

  void load() {
    final raw = Prefs.instance.getString(_key);
    if (raw == null) return;
    try {
      final map = asMap(jsonDecode(raw));
      if (map != null) value = IdlixUser.fromJson(map);
    } catch (_) {}
  }

  void setAuthenticated(IdlixUser user) {
    value = user;
    Prefs.instance.setString(_key, jsonEncode(user.toJson()));
  }

  void setGuest() {
    value = null;
    Prefs.instance.remove(_key);
  }
}
