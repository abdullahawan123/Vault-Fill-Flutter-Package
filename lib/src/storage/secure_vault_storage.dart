import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/vault_credential.dart';
import 'vault_storage_adapter.dart';

/// Encrypted storage that uses the Android Keystore, the Apple Keychain, or
/// the closest match on other platforms.
class SecureVaultStorage implements VaultStorageAdapter {
  /// Creates encrypted storage.
  ///
  /// Vaults with different [namespace]s do not share data. Pass your own
  /// [storage] to change platform options.
  const SecureVaultStorage({
    this.namespace = 'default',
    this._storage = defaultStorage,
  });

  /// The plugin settings used by default.
  ///
  /// On Apple devices, data can be read only while the device is unlocked and
  /// is not moved to another device.
  static const FlutterSecureStorage defaultStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
    mOptions: MacOsOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  /// The name of this vault.
  final String namespace;

  final FlutterSecureStorage _storage;

  // Each change reads, edits, then writes. Running changes one at a time, across
  // all instances, stops two of them from overwriting each other.
  static Future<void> _queue = Future<void>.value();

  String get _credentialsKey => 'vault_fill.$namespace.credentials';
  String get _blockedKey => 'vault_fill.$namespace.blocked';

  static Future<T> _runInOrder<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<List<VaultCredential>> readAll() => _runInOrder(_read);

  @override
  Future<void> write(VaultCredential credential) => _runInOrder(() async {
    final items = await _read();
    items.removeWhere((item) => item.id == credential.id);
    await _write(items..add(credential));
  });

  @override
  Future<void> delete(String id) => _runInOrder(() async {
    final items = await _read();
    items.removeWhere((item) => item.id == id);
    await _write(items);
  });

  @override
  Future<Set<String>> readBlockedDomains() => _runInOrder(
    () async => (await _readList(_blockedKey)).whereType<String>().toSet(),
  );

  @override
  Future<void> writeBlockedDomains(Set<String> domains) => _runInOrder(
    () => _storage.write(key: _blockedKey, value: jsonEncode(domains.toList())),
  );

  @override
  Future<void> clear() => _runInOrder(() async {
    await _storage.delete(key: _credentialsKey);
    await _storage.delete(key: _blockedKey);
  });

  Future<List<VaultCredential>> _read() async {
    try {
      return [
        for (final item in await _readList(_credentialsKey))
          VaultCredential.fromJson((item! as Map).cast<String, Object?>()),
      ];
    } on VaultStorageException {
      rethrow;
    } catch (_) {
      // The original error may quote stored data, so it is not passed on.
      throw const VaultStorageException('The saved logins could not be read.');
    }
  }

  Future<void> _write(List<VaultCredential> items) => _storage.write(
    key: _credentialsKey,
    value: jsonEncode([for (final item in items) item.toJson()]),
  );

  Future<List<Object?>> _readList(String key) async {
    final raw = await _storage.read(key: key);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List).cast<Object?>();
    } catch (_) {
      throw const VaultStorageException('The stored vault data is damaged.');
    }
  }
}
