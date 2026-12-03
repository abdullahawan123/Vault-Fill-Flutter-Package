import '../models/vault_credential.dart';

/// The storage behind a vault.
///
/// Implement this to use your own backend, Hive, or anything else.
abstract interface class VaultStorageAdapter {
  /// Returns every saved credential, in any order.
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

  /// Deletes everything in this vault.
  Future<void> clear();
}

/// Thrown when stored vault data cannot be understood.
class VaultStorageException implements Exception {
  /// Creates an exception.
  const VaultStorageException(this.message);

  /// What went wrong. Never contains a password.
  final String message;

  @override
  String toString() => 'VaultStorageException: $message';
}

/// Storage that is lost when the app closes. Good for tests and demos.
class InMemoryVaultStorage implements VaultStorageAdapter {
  /// Creates storage holding [initial].
  InMemoryVaultStorage([Iterable<VaultCredential> initial = const []])
    : _items = {for (final item in initial) item.id: item};

  final Map<String, VaultCredential> _items;
  Set<String> _blocked = {};

  @override
  Future<List<VaultCredential>> readAll() async => _items.values.toList();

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
  Future<void> clear() async {
    _items.clear();
    _blocked = {};
  }
}
