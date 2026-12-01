import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../sync/sync_settings.dart';

abstract class CredentialStore {
  Future<SyncSettings?> load();
  Future<void> save(SyncSettings settings);
  Future<void> clear();
}

class PlatformCredentialStore implements CredentialStore {
  PlatformCredentialStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'assetdesk.webdav.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<SyncSettings?> load() async {
    final value = await _storage.read(key: _key);
    if (value == null) return null;
    return SyncSettings.fromJson(
      Map<String, dynamic>.from(jsonDecode(value) as Map),
    );
  }

  @override
  Future<void> save(SyncSettings settings) =>
      _storage.write(key: _key, value: jsonEncode(settings.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class MemoryCredentialStore implements CredentialStore {
  SyncSettings? _settings;

  @override
  Future<SyncSettings?> load() async => _settings;

  @override
  Future<void> save(SyncSettings settings) async => _settings = settings;

  @override
  Future<void> clear() async => _settings = null;
}
