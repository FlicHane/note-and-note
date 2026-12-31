import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class SecretStore {
  Future<String?> readToken();

  Future<void> writeToken(String token);

  Future<void> deleteToken();
}

class FlutterSecretStore implements SecretStore {
  FlutterSecretStore({
    FlutterSecureStorage? storage,
    this.key = 'flics_thing.gitee_token',
  }) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final String key;

  @override
  Future<String?> readToken() => _storage.read(key: key);

  @override
  Future<void> writeToken(String token) =>
      _storage.write(key: key, value: token);

  @override
  Future<void> deleteToken() => _storage.delete(key: key);
}
