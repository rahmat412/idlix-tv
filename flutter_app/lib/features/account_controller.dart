import 'package:flutter/foundation.dart';

import '../core/models/auth.dart';
import '../core/repository/auth_repository.dart';
import '../core/store/auth_session_store.dart';
import '../l10n/strings.dart';

/// Sign-in form and device list, shared by both account screens.
class AccountController extends ChangeNotifier {
  AccountController({AuthRepository? repository})
    : _repo = repository ?? AuthRepository.instance {
    _auth.addListener(_onAuth);
    if (_auth.isAuthenticated) loadSessions();
  }

  final AuthRepository _repo;
  final _auth = AuthSessionStore.instance;

  bool signingIn = false, refreshing = false, signingOut = false, loadingSessions = false;
  List<AuthSession> sessions = const [];
  String? message, error;

  /// Set when the account is on too many devices.
  LoginDeviceLimit? deviceLimit;
  bool _disposed = false;

  IdlixUser? get user => _auth.value;

  void _onAuth() {
    if (!_auth.isAuthenticated) sessions = const [];
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void clearMessages() {
    if (message == null && error == null) return;
    message = error = null;
    notifyListeners();
  }

  void dismissDeviceLimit() {
    deviceLimit = null;
    notifyListeners();
  }

  Future<bool> signIn(String identifier, String password, {bool replace = false}) async {
    if (signingIn) return false;
    signingIn = true;
    message = error = null;
    deviceLimit = null;
    notifyListeners();
    final result = await _repo.login(identifier, password, replaceExistingSessions: replace);
    signingIn = false;
    switch (result) {
      case LoginSuccess(:final user):
        message = S.current.accountSignInSuccess(user.effectiveName);
        loadSessions();
      case LoginDeviceLimit():
        deviceLimit = result;
      case LoginError(message: final m):
        error = m;
    }
    notifyListeners();
    return result is LoginSuccess;
  }

  Future<void> _guard(Future<void> Function() run) async {
    message = error = null;
    notifyListeners();
    try {
      await run();
    } on AuthException catch (e) {
      error = e.message;
    } catch (_) {
      error = S.current.unableToConnect;
    }
  }

  Future<void> refresh() async {
    if (refreshing) return;
    refreshing = true;
    await _guard(() async {
      await _repo.refreshUser();
      message = S.current.accountRefreshedSuccess;
    });
    refreshing = false;
    notifyListeners();
  }

  Future<void> signOut({bool everywhere = false}) async {
    if (signingOut) return;
    signingOut = true;
    await _guard(() async {
      await _repo.logout(everywhere: everywhere);
      message = S.current.accountSignedOutSuccess;
    });
    signingOut = false;
    notifyListeners();
  }

  Future<void> loadSessions() async {
    if (loadingSessions) return;
    loadingSessions = true;
    notifyListeners();
    try {
      sessions = await _repo.sessions();
    } catch (e) {
      debugPrint('Sessions unavailable: $e');
    }
    loadingSessions = false;
    notifyListeners();
  }

  Future<void> revoke(AuthSession s) async {
    await _guard(() => _repo.revoke(s.sessionHandle));
    notifyListeners();
    if (error == null) await loadSessions();
  }

  Future<void> logoutOthers() async {
    await _guard(_repo.logoutOthers);
    notifyListeners();
    if (error == null) await loadSessions();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuth);
    super.dispose();
  }
}
