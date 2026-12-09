import '../models/vault_credential.dart';

/// The storage behind a vault.
///
/// Implement this to use your own backend, Hive, or anything else. Also
/// implement [VaultFineGrainedStorage] when your storage can read one login
/// at a time. Without it, vault_fill falls back to [readAll].
abstract interface class VaultStorageAdapter {
  /// Returns every saved credential, with passwords, in any order.
  Future<List<VaultCredential>> readAll();

  /// Saves [credential], replacing any entry with the same
  /// [VaultCredential.id].
  Future<void> write(VaultCredential credential);

  /// Deletes the credential with this [id], if there is one.
  Future<void> delete(String id);

  /// Returns the domains for which the user chose "Never".
  Future<Set<String>> readBlockedDomains();

  /// Replaces the list of domains for which the user chose "Never".
  Future<void> writeBlockedDomains(Set<String> domains);

  /// Deletes everything in this vault, including the "Never" domains.
  Future<void> clear();
}

/// Storage that can list logins without passwords and read one login at a
/// time.
///
/// vault_fill uses these methods when a storage implements them, so that
/// listing logins never decrypts a password, and filling one decrypts only
/// that one.
abstract interface class VaultFineGrainedStorage
    implements VaultStorageAdapter {
  /// Returns every saved credential with an empty password.
  Future<List<VaultCredential>> readAllWithoutPasswords();

  /// Returns the credential with this [id], with its password, or null.
  Future<VaultCredential?> read(String id);

  /// Deletes every credential but keeps the "Never" domains.
  Future<void> clearCredentials();

  /// Deletes everything in this vault, even when its data cannot be read.
  Future<void> reset();
}

/// Thrown when stored vault data cannot be understood.
class VaultStorageException implements Exception {
  /// Creates an exception.
  const VaultStorageException(this.message, {this.isCorrupted = false});

  /// What went wrong. Never contains a password.
  final String message;

  /// Whether the vault's list of logins is damaged, so that nothing can be
  /// loaded until it is reset with `VaultFillController.resetCorrupted`.
  ///
  /// This happens, for example, when Android restores encrypted data from a
  /// backup onto a device that does not have the key.
  final bool isCorrupted;

  @override
  String toString() =>
      'VaultStorageException: $message'
      '${isCorrupted ? ' (corrupted)' : ''}';
}

/// Storage that is lost when the app closes. Good for tests and demos.
class InMemoryVaultStorage implements VaultFineGrainedStorage {
  /// Creates storage holding [initial].
  InMemoryVaultStorage([Iterable<VaultCredential> initial = const []])
    : _items = {for (final item in initial) item.id: item};

  final Map<String, VaultCredential> _items;
  Set<String> _blocked = {};

  @override
  Future<List<VaultCredential>> readAll() async => _items.values.toList();

  @override
  Future<List<VaultCredential>> readAllWithoutPasswords() async => [
    for (final item in _items.values) item.withoutPassword(),
  ];

  @override
  Future<VaultCredential?> read(String id) async => _items[id];

  @override
  Future<void> write(VaultCredential credential) async =>
      _items[credential.id] = credential;

  @override
  Future<void> delete(String id) async => _items.remove(id);

  @override
  Future<Set<String>> readBlockedDomains() async => {..._blocked};

  @override
  Future<void> writeBlockedDomains(Set<String> domains) async =>
      _blocked = {...domains};

  @override
  Future<void> clearCredentials() async => _items.clear();

  @override
  Future<void> clear() async {
    _items.clear();
    _blocked = {};
  }

  @override
  Future<void> reset() => clear();
}
