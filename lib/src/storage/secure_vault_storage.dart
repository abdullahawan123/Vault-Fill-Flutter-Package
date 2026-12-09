import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/vault_credential.dart';
import 'vault_storage_adapter.dart';

/// Encrypted storage that uses the Android Keystore or the Apple Keychain.
///
/// Each vault, named by its [namespace], keeps:
///
/// - `vault_fill.<namespace>.index`: the logins without passwords.
/// - `vault_fill.<namespace>.cred.<hash>`: one password per login. The key
///   is a SHA-256 hash, so key names never reveal a username or site.
/// - `vault_fill.<namespace>.blocked`: the domains for which the user chose
///   "Never".
///
/// Listing logins reads only the index. Filling one login decrypts only its
/// own password. Data saved by vault_fill 0.2 and earlier is moved to this
/// layout the first time the vault is used.
class SecureVaultStorage implements VaultFineGrainedStorage {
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

  /// The version of the stored data that this class writes.
  static const int schemaVersion = 2;

  /// The name of this vault.
  final String namespace;

  final FlutterSecureStorage _storage;

  static Future<void> _queue = Future<void>.value();

  String get _prefix => 'vault_fill.$namespace';
  String get _indexKey => '$_prefix.index';
  String get _legacyKey => '$_prefix.credentials';
  String get _blockedKey => '$_prefix.blocked';
  String _entryKey(String storageId) =>
      '$_prefix.cred.${sha256.convert(utf8.encode(storageId))}';

  static Future<T> _runInOrder<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<List<VaultCredential>> readAllWithoutPasswords() => _runInOrder(
    () async => [for (final item in (await _loadIndex()).values) item.login],
  );

  @override
  Future<List<VaultCredential>> readAll() => _runInOrder(() async {
    final index = await _loadIndex();
    final result = <VaultCredential>[];
    var pruned = false;
    for (final entry in index.entries.toList()) {
      final password = await _readPassword(entry.value);
      if (password == null) {
        index.remove(entry.key);
        pruned = true;
      } else {
        result.add(entry.value.login.copyWith(password: password));
      }
    }
    if (pruned) await _writeIndex(index);
    return result;
  });

  @override
  Future<VaultCredential?> read(String id) => _runInOrder(() async {
    final index = await _loadIndex();
    final item = index[id];
    if (item == null) return null;
    final raw = await _readRaw(_entryKey(item.storageId));
    if (raw == null) {
      index.remove(id);
      await _writeIndex(index);
      return null;
    }
    final password = _parsePassword(raw, item.storageId);
    if (password == null) {
      await _storage.delete(key: _entryKey(item.storageId));
      index.remove(id);
      await _writeIndex(index);
      throw const VaultStorageException(
        'A saved login could not be read, so it was removed.',
      );
    }
    return item.login.copyWith(password: password);
  });

  @override
  Future<void> write(VaultCredential credential) => _runInOrder(() async {
    final index = await _loadIndex();
    final old = index[credential.id];
    index[credential.id] = _IndexItem(
      credential.id,
      credential.withoutPassword(),
    );
    await _writeIndex(index);
    await _storage.write(
      key: _entryKey(credential.id),
      value: jsonEncode({
        'v': schemaVersion,
        'id': credential.id,
        'password': credential.password,
      }),
    );
    if (old != null && old.storageId != credential.id) {
      await _storage.delete(key: _entryKey(old.storageId));
    }
  });

  @override
  Future<void> delete(String id) => _runInOrder(() async {
    final index = await _loadIndex();
    final item = index.remove(id);
    await _storage.delete(key: _entryKey(item?.storageId ?? id));
    if (item != null) await _writeIndex(index);
  });

  @override
  Future<Set<String>> readBlockedDomains() => _runInOrder(_readBlocked);

  @override
  Future<void> writeBlockedDomains(Set<String> domains) =>
      _runInOrder(() => _writeBlocked(domains));

  @override
  Future<void> clearCredentials() => _runInOrder(() async {
    final index = await _loadIndex();
    for (final item in index.values) {
      await _storage.delete(key: _entryKey(item.storageId));
    }
    await _storage.delete(key: _legacyKey);
    await _writeIndex({});
  });

  @override
  Future<void> clear() => _runInOrder(() async {
    final index = await _loadIndex();
    for (final item in index.values) {
      await _storage.delete(key: _entryKey(item.storageId));
    }
    await _deleteFixedKeys();
  });

  @override
  Future<void> reset() => _runInOrder(() async {
    final keys = {...await _indexedEntryKeys(), ...await _listedEntryKeys()};
    for (final key in keys) {
      await _storage.delete(key: key);
    }
    await _deleteFixedKeys();
  });

  Future<Set<String>> _indexedEntryKeys() async {
    try {
      final raw = await _storage.read(key: _indexKey);
      if (raw == null) return {};
      final dropped = <String>[];
      return {
        for (final item in _parseIndex(raw, dropped).values)
          _entryKey(item.storageId),
        for (final storageId in dropped) _entryKey(storageId),
      };
    } on Object {
      return {};
    }
  }

  Future<Set<String>> _listedEntryKeys() async {
    final pattern = RegExp(
      '^${RegExp.escape(_prefix)}\\.cred\\.[0-9a-f]{64}\$',
    );
    try {
      return (await _storage.readAll()).keys.where(pattern.hasMatch).toSet();
    } on Object {
      return {};
    }
  }

  Future<void> _deleteFixedKeys() async {
    await _storage.delete(key: _indexKey);
    await _storage.delete(key: _blockedKey);
    await _storage.delete(key: _legacyKey);
  }

  Future<String?> _readRaw(String key, {bool isIndex = false}) async {
    try {
      return await _storage.read(key: key);
    } on Object {
      if (isIndex) throw _corrupted;
      return '';
    }
  }

  static const VaultStorageException _corrupted = VaultStorageException(
    'The saved logins could not be read.',
    isCorrupted: true,
  );

  Future<Map<String, _IndexItem>> _loadIndex() async {
    final raw = await _readRaw(_indexKey, isIndex: true);
    if (raw == null) return _migrate();
    final dropped = <String>[];
    final index = _parseIndex(raw, dropped);
    for (final storageId in dropped) {
      await _storage.delete(key: _entryKey(storageId));
    }
    final stale = [
      for (final MapEntry(:key, :value) in index.entries)
        if (value.storageId != key) value,
    ];
    if (stale.isNotEmpty || dropped.isNotEmpty) {
      for (final item in stale) {
        final password = await _readPassword(item);
        index.remove(item.login.id);
        if (password != null) {
          final login = item.login.copyWith(password: password);
          await _storage.write(
            key: _entryKey(login.id),
            value: _entryJson(login.id, password),
          );
          index[login.id] = _IndexItem(login.id, item.login);
        }
        await _storage.delete(key: _entryKey(item.storageId));
      }
      await _writeIndex(index);
    }
    return index;
  }

  Map<String, _IndexItem> _parseIndex(String raw, List<String> dropped) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw _corrupted;
    }
    if (decoded is! Map<String, Object?>) throw _corrupted;
    final version = decoded['v'];
    if (version is! int) throw _corrupted;
    if (version > schemaVersion) {
      throw const VaultStorageException(
        'The saved logins were written by a newer version of vault_fill.',
      );
    }
    final items = decoded['items'];
    if (items is! List<Object?>) throw _corrupted;
    final index = <String, _IndexItem>{};
    for (final item in items) {
      if (item is! Map<String, Object?>) throw _corrupted;
      final storageId = item['id'];
      final VaultCredential login;
      try {
        login = VaultCredential.fromJson(item).withoutPassword();
      } on FormatException {
        throw _corrupted;
      }
      if (storageId is! String) throw _corrupted;
      final existing = index[login.id];
      if (existing == null || login.lastUsed.isAfter(existing.login.lastUsed)) {
        if (existing != null) dropped.add(existing.storageId);
        index[login.id] = _IndexItem(storageId, login);
      } else {
        dropped.add(storageId);
      }
    }
    return index;
  }

  Future<void> _writeIndex(Map<String, _IndexItem> index) => _storage.write(
    key: _indexKey,
    value: jsonEncode({
      'v': schemaVersion,
      'items': [
        for (final item in index.values)
          {'id': item.storageId, ...item.login.toJson()},
      ],
    }),
  );

  String _entryJson(String storageId, String password) =>
      jsonEncode({'v': schemaVersion, 'id': storageId, 'password': password});

  Future<String?> _readPassword(_IndexItem item) async {
    final raw = await _readRaw(_entryKey(item.storageId));
    if (raw == null) return null;
    final password = _parsePassword(raw, item.storageId);
    if (password == null) await _storage.delete(key: _entryKey(item.storageId));
    return password;
  }

  String? _parsePassword(String raw, String storageId) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?> &&
          decoded['v'] is int &&
          decoded['id'] == storageId) {
        final password = decoded['password'];
        if (password is String && password.isNotEmpty) return password;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<Set<String>> _readBlocked() async {
    final String? raw;
    try {
      raw = await _storage.read(key: _blockedKey);
    } on Object {
      return {};
    }
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      final list = switch (decoded) {
        final List<Object?> v1 => v1,
        {'v': final int _, 'domains': final List<Object?> domains} => domains,
        _ => const <Object?>[],
      };
      return {
        for (final item in list.whereType<String>())
          if (VaultCredential.normalizeDomain(item) case final d
              when d.isNotEmpty)
            d,
      };
    } on FormatException {
      return {};
    }
  }

  Future<void> _writeBlocked(Set<String> domains) => _storage.write(
    key: _blockedKey,
    value: jsonEncode({
      'v': schemaVersion,
      'domains': [
        for (final domain in domains)
          if (VaultCredential.normalizeDomain(domain) case final d
              when d.isNotEmpty)
            d,
      ]..sort(),
    }),
  );

  Future<Map<String, _IndexItem>> _migrate() async {
    final legacy = await _readRaw(_legacyKey, isIndex: true);
    final logins = <String, VaultCredential>{};
    if (legacy != null && legacy.isNotEmpty) {
      final Object? decoded;
      try {
        decoded = jsonDecode(legacy);
      } on FormatException {
        throw _corrupted;
      }
      if (decoded is! List<Object?>) throw _corrupted;
      for (final item in decoded) {
        if (item is! Map<String, Object?>) continue;
        final VaultCredential login;
        try {
          login = VaultCredential.fromJson(item);
        } on FormatException {
          continue;
        }
        if (login.domain.isEmpty ||
            login.username.isEmpty ||
            login.password.isEmpty) {
          continue;
        }
        final existing = logins[login.id];
        if (existing == null || login.lastUsed.isAfter(existing.lastUsed)) {
          logins[login.id] = login;
        }
      }
    }
    for (final login in logins.values) {
      await _storage.write(
        key: _entryKey(login.id),
        value: _entryJson(login.id, login.password),
      );
    }
    final hadBlocked = await _readRaw(_blockedKey) != null;
    final blocked = await _readBlocked();
    final index = {
      for (final login in logins.values)
        login.id: _IndexItem(login.id, login.withoutPassword()),
    };
    await _writeIndex(index);
    if (hadBlocked) await _writeBlocked(blocked);
    if (legacy != null) await _storage.delete(key: _legacyKey);
    return index;
  }
}

class _IndexItem {
  const _IndexItem(this.storageId, this.login);

  final String storageId;
  final VaultCredential login;
}
