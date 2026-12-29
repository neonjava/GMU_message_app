import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'local_store.dart';

/// Keeps the sign-in token.
abstract interface class SecretStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// On Android the token is encrypted with a key held by the system keystore.
///
/// Browsers have no such place, so there it goes in ordinary site storage,
/// like any web app that signs in with a token.
SecretStore createSecretStore(LocalStore settings) =>
    kIsWeb ? SettingsSecretStore(settings) : KeystoreSecretStore();

class KeystoreSecretStore implements SecretStore {
  static const _key = 'session';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } on Exception {
      // Restored from a backup onto a phone with a different key: sign in
      // again.
      await _storage.deleteAll();
      return null;
    }
  }

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

class SettingsSecretStore implements SecretStore {
  SettingsSecretStore(this._settings);

  final LocalStore _settings;

  @override
  Future<String?> read() async => _settings.get('session')?['value'] as String?;

  @override
  Future<void> write(String value) =>
      _settings.put('session', {'value': value});

  @override
  Future<void> delete() => _settings.remove('session');
}
