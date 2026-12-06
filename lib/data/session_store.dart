import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SessionStore {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<String?> readPhone();
  Future<void> saveTokens(String accessToken, String refreshToken);
  Future<void> savePhone(String phone);
  Future<void> clear();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _accessKey = 'bcall_access_token';
  static const _refreshKey = 'bcall_refresh_token';
  static const _phoneKey = 'bcall_account_phone';

  @override
  Future<String?> readAccessToken() => _storage.read(key: _accessKey);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _refreshKey);

  @override
  Future<String?> readPhone() => _storage.read(key: _phoneKey);

  @override
  Future<void> saveTokens(String accessToken, String refreshToken) async {
    await _storage.write(key: _accessKey, value: accessToken);
    await _storage.write(key: _refreshKey, value: refreshToken);
  }

  @override
  Future<void> savePhone(String phone) =>
      _storage.write(key: _phoneKey, value: phone);

  @override
  Future<void> clear() => _storage.deleteAll();
}

class MemorySessionStore implements SessionStore {
  String? _accessToken;
  String? _refreshToken;
  String? _phone;

  @override
  Future<String?> readAccessToken() async => _accessToken;

  @override
  Future<String?> readRefreshToken() async => _refreshToken;

  @override
  Future<String?> readPhone() async => _phone;

  @override
  Future<void> saveTokens(String accessToken, String refreshToken) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
  }

  @override
  Future<void> savePhone(String phone) async {
    _phone = phone;
  }

  @override
  Future<void> clear() async {
    _accessToken = null;
    _refreshToken = null;
    _phone = null;
  }
}
