import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';
import 'models.dart';

/// Tokens are kept in Android Keystore-backed storage.
class SecureTokenStore implements TokenStore {
  final _storage = const FlutterSecureStorage();

  @override
  Future<({String access, String refresh})?> read() async {
    try {
      final access = await _storage.read(key: 'access');
      final refresh = await _storage.read(key: 'refresh');
      return access == null || refresh == null ? null : (access: access, refresh: refresh);
    } catch (_) {
      await _storage.deleteAll(); // unreadable after a restore to a new device
      return null;
    }
  }

  @override
  Future<void> write(String access, String refresh) async {
    await _storage.write(key: 'access', value: access);
    await _storage.write(key: 'refresh', value: refresh);
  }

  @override
  Future<void> clear() => _storage.deleteAll();
}

/// Who is signed in. `user == null` means guest.
class Session extends ChangeNotifier {
  Session(this.api) {
    api.onSessionLost = () {
      user = null;
      notifyListeners();
    };
  }

  final ApiClient api;
  User? user;
  bool hasTokens = false;

  /// Hooks used by push notifications.
  Future<void> Function()? onSignedIn;
  Future<String?> Function()? deviceToken;

  bool get signedIn => user != null || hasTokens;

  Future<void> restore() async {
    hasTokens = await api.store.read() != null;
    if (!hasTokens) return;
    try {
      await reload();
      onSignedIn?.call();
    } on ApiException catch (e) {
      // Offline start keeps the session; screens retry later.
      if (e.needsLogin || e.status == 403) hasTokens = false;
      notifyListeners();
    }
  }

  Future<void> reload() async {
    user = User.fromJson(await api.get('/me'));
    notifyListeners();
  }

  Future<void> _start(Json result) async {
    await api.store.write(result['accessToken'] as String, result['refreshToken'] as String);
    hasTokens = true;
    user = User.fromJson(result['user'] as Json);
    notifyListeners();
    onSignedIn?.call();
  }

  Future<void> login(String email, String password) async =>
      _start(await api.post('/auth/login', {'email': email, 'password': password}));

  Future<void> register(Json form) async => _start(await api.post('/auth/register', form));

  Future<void> changePassword(String current, String next) async {
    final r = await api.post('/auth/change-password', {'currentPassword': current, 'password': next});
    await api.store.write(r['accessToken'] as String, r['refreshToken'] as String);
  }

  Future<void> logout() async {
    final tokens = await api.store.read();
    if (tokens != null) {
      try {
        final device = await deviceToken?.call();
        await api.post('/auth/logout', {'refreshToken': tokens.refresh, 'deviceToken': ?device});
      } on ApiException {
        // Signing out locally must work offline too.
      }
    }
    await forget();
  }

  Future<void> forget() async {
    await api.store.clear();
    hasTokens = false;
    user = null;
    notifyListeners();
  }

  void update(User next) {
    user = next;
    notifyListeners();
  }
}
