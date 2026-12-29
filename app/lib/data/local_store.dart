import 'dart:convert';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// Small key and value storage on the device, used as the offline cache.
abstract interface class LocalStore {
  Future<void> put(String key, Json value);
  Future<void> remove(String key);
  Json? get(String key);

  /// Every value whose key starts with [prefix].
  List<Json> all(String prefix);
  Future<void> clear();
  Future<void> close();
}

class HiveStore implements LocalStore {
  HiveStore._(this._box);

  static Future<HiveStore> open(String name) async {
    try {
      return HiveStore._(await Hive.openBox<String>(name));
    } on HiveError {
      // The server has everything, so a damaged cache is not worth a crash.
      await Hive.deleteBoxFromDisk(name);
      return HiveStore._(await Hive.openBox<String>(name));
    }
  }

  final Box<String> _box;

  @override
  Future<void> put(String key, Json value) => _box.put(key, jsonEncode(value));

  @override
  Future<void> remove(String key) => _box.delete(key);

  @override
  Json? get(String key) {
    final text = _box.get(key);
    return text == null ? null : jsonDecode(text) as Json;
  }

  @override
  List<Json> all(String prefix) => [
    for (final key in _box.keys.cast<String>())
      if (key.startsWith(prefix)) get(key)!,
  ];

  @override
  Future<void> clear() => _box.clear();

  @override
  Future<void> close() => _box.close();
}

/// Forgets everything when the app closes. Used by demo mode and tests.
class MemoryStore implements LocalStore {
  final _values = <String, String>{};

  @override
  Future<void> put(String key, Json value) async =>
      _values[key] = jsonEncode(value);

  @override
  Future<void> remove(String key) async => _values.remove(key);

  @override
  Json? get(String key) {
    final text = _values[key];
    return text == null ? null : jsonDecode(text) as Json;
  }

  @override
  List<Json> all(String prefix) => [
    for (final key in _values.keys)
      if (key.startsWith(prefix)) get(key)!,
  ];

  @override
  Future<void> clear() async => _values.clear();

  @override
  Future<void> close() async {}
}
