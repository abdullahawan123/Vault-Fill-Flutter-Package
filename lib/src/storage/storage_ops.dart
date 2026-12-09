import '../models/vault_credential.dart';
import 'vault_storage_adapter.dart';

/// Lists [storage]'s logins with empty passwords.
Future<List<VaultCredential>> readListOf(VaultStorageAdapter storage) async {
  if (storage is VaultFineGrainedStorage) {
    return storage.readAllWithoutPasswords();
  }
  return [for (final item in await storage.readAll()) item.withoutPassword()];
}

/// Reads one login, with its password, from [storage].
Future<VaultCredential?> readOneOf(
  VaultStorageAdapter storage,
  String id,
) async {
  if (storage is VaultFineGrainedStorage) return storage.read(id);
  for (final item in await storage.readAll()) {
    if (item.id == id) return item;
  }
  return null;
}

/// Deletes every login in [storage] but keeps the "Never" domains.
Future<void> clearCredentialsOf(VaultStorageAdapter storage) async {
  if (storage is VaultFineGrainedStorage) return storage.clearCredentials();
  for (final item in await storage.readAll()) {
    await storage.delete(item.id);
  }
}

/// Deletes everything in [storage], even when it cannot be read.
Future<void> resetStorage(VaultStorageAdapter storage) async {
  if (storage is VaultFineGrainedStorage) return storage.reset();
  await storage.clear();
}
