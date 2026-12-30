import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/frappe_client.dart';

/// Keep temporary delegation data in the delegated client's memory only.
class SessionPreferences {
  const SessionPreferences(this.client, {this.sensitive = false});

  final FrappeApiClient? client;
  final bool sensitive;
  static const _secure = FlutterSecureStorage();
  static const _secureIndex = 'asoud_sensitive_preference_keys_v1';
  static final _updates = <String, Future<void>>{};

  /// Serialize a read/modify/write with writes to the same calendar scope.
  /// This queue is independent of network work, so logout cannot deadlock it.
  Future<bool> update(String key, String Function(String?) transform) {
    final previous = _updates[key] ?? Future<void>.value();
    final result = previous.then((_) async => write(key, transform(await read(key))));
    final settled = result.then<void>((_) {}, onError: (Object _) {});
    _updates[key] = settled;
    settled.then((_) {
      if (identical(_updates[key], settled)) _updates.remove(key);
    });
    return result;
  }

  Future<void> _index(String key) async {
    final preferences = await SharedPreferences.getInstance();
    final keys = {...?preferences.getStringList(_secureIndex), key};
    if (!await preferences.setStringList(_secureIndex, keys.toList())) {
      throw StateError('ثبت محدوده ذخیره‌سازی امن انجام نشد.');
    }
  }

  bool get isolated => isPersonnelRepresentation(client);

  Future<String?> read(String key) async {
    if (isolated) return (await localStoreFor(client!).get('preference:$key'))?.payload['value'] as String?;
    final preferences = await SharedPreferences.getInstance();
    if (!sensitive) return preferences.getString(key);
    final saved = await _secure.read(key: key);
    if (saved != null) {
      await _index(key);
      await preferences.remove(key);
      return saved;
    }
    final legacy = preferences.getString(key);
    if (legacy == null) return null;
    // Secure write must succeed before removing the legacy copy (including pending work).
    await _index(key);
    await _secure.write(key: key, value: legacy);
    await preferences.remove(key);
    return legacy;
  }

  static Future<Set<String>> sensitiveKeys(String prefix) async => {
    ...((await SharedPreferences.getInstance()).getStringList(_secureIndex) ?? [])
        .where((key) => key.startsWith(prefix)),
    ...(await SharedPreferences.getInstance()).getKeys().where((key) => key.startsWith(prefix)),
  };

  Future<bool> write(String key, String value) async {
    if (!isolated) {
      if (sensitive) {
        await _index(key);
        await _secure.write(key: key, value: value);
        await (await SharedPreferences.getInstance()).remove(key);
        return true;
      }
      return (await SharedPreferences.getInstance()).setString(key, value);
    }
    await localStoreFor(client!).save(
      id: 'preference:$key',
      entityType: 'session_preference',
      payload: {'value': value},
    );
    return true;
  }

  Future<void> remove(String key) async {
    if (isolated) {
      await localStoreFor(client!).delete('preference:$key');
    } else {
      if (sensitive) {
        await _secure.delete(key: key);
        final preferences = await SharedPreferences.getInstance();
        final keys = preferences.getStringList(_secureIndex) ?? [];
        keys.remove(key);
        await preferences.setStringList(_secureIndex, keys);
      }
      await (await SharedPreferences.getInstance()).remove(key);
    }
  }
}
