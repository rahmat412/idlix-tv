import '../models/auth.dart';
import '../net/api_client.dart';
import '../store/auth_session_store.dart';
import '../util/json.dart';
import 'idlix_repository.dart';

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository._();
  static final instance = AuthRepository._();

  final _api = ApiClient.instance;
  final _store = AuthSessionStore.instance;

  static IdlixUser? _user(ApiResponse r) {
    final u = asMap(r.json['user']);
    return u == null ? null : IdlixUser.fromJson(u);
  }

  /// Validates the cached session at startup. Transient errors keep it.
  Future<void> bootstrap() async {
    if (!_store.isAuthenticated && !_api.cookieJar.hasAuthCookies(_api.url('/'))) return;
    try {
      await refreshUser();
    } catch (_) {}
  }

  Future<IdlixUser> refreshUser() async {
    final r = await _api.get(_api.url('/api/auth/me'));
    if (r.status == 401) {
      clearLocalSession();
      throw const AuthException('Sesi akun telah berakhir');
    }
    if (!r.ok) throw AuthException(r.errorMessage());
    final user = _user(r);
    if (user == null) throw const AuthException('Data akun kosong');
    _store.setAuthenticated(user);
    return user;
  }

  Future<LoginResult> login(
    String identifier,
    String password, {
    bool replaceExistingSessions = false,
  }) async {
    final id = identifier.trim();
    if (id.isEmpty || password.isEmpty) {
      return const LoginError('Email/username dan password wajib diisi.');
    }
    try {
      final r = await _api.post(_api.url('/api/auth/login'), {
        'identifier': id,
        'password': password,
        if (replaceExistingSessions) 'replaceExistingSessions': true,
      });
      if (r.ok) {
        final user = _user(r) ?? await refreshUser();
        _store.setAuthenticated(user);
        IdlixRepository.clearPlaybackCache();
        return LoginSuccess(user);
      }
      final err = r.error;
      if (err?.code == 'AUTH_DEVICE_LIMIT_REACHED') {
        final limit = (err!.limit ?? 1).clamp(1, 1 << 30);
        return LoginDeviceLimit(limit, (err.currentCount ?? limit).clamp(limit, 1 << 30));
      }
      return LoginError(
        r.errorMessage(switch (r.status) {
          401 => 'Email/username atau password salah.',
          429 => 'Terlalu banyak percobaan login. Silakan coba lagi nanti.',
          _ => 'Gagal masuk (HTTP ${r.status}).',
        }),
        code: err?.code,
        retryAfter: err?.retryAfter,
      );
    } on AuthException catch (e) {
      return LoginError(e.message);
    } catch (_) {
      return const LoginError('Gagal terhubung ke server IDLIX.');
    }
  }

  /// A local logout always succeeds locally; "everywhere" needs the server.
  Future<void> logout({bool everywhere = false}) async {
    try {
      final r = await _api.post(
        _api.url('/api/auth/logout'),
        {'scope': everywhere ? 'everywhere' : 'local'},
      );
      if (everywhere && !r.ok && r.status != 401) throw AuthException(r.errorMessage());
    } catch (_) {
      if (everywhere) rethrow;
    }
    clearLocalSession();
  }

  Future<List<AuthSession>> sessions() async {
    final r = await _api.get(_api.url('/api/auth/sessions'));
    if (!r.ok) throw AuthException(r.errorMessage());
    return asList(r.json['sessions'], AuthSession.fromJson)
        .where((s) => s.status.toLowerCase() == 'active')
        .toList();
  }

  Future<void> revoke(String handle) =>
      _command('/api/auth/sessions/revoke', {'sessionHandle': handle});

  Future<void> logoutOthers() => _command('/api/auth/sessions/logout-others', const {});

  Future<void> _command(String path, Json body) async {
    final r = await _api.post(_api.url(path), body);
    if (!r.ok) throw AuthException(r.errorMessage());
  }

  void clearLocalSession() {
    _api.cookieJar.clearAuthCookies();
    _store.setGuest();
    IdlixRepository.clearPlaybackCache();
  }
}
