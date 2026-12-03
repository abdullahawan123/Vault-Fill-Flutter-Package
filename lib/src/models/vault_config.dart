import '../security/vault_authenticator.dart';
import '../storage/secure_vault_storage.dart';
import '../storage/vault_storage_adapter.dart';

/// Where logins are stored and how they are protected.
enum StorageMode {
  /// Encrypted storage from `flutter_secure_storage`.
  encrypted,

  /// Like [encrypted], but the user must also pass a biometric check (or
  /// enter the device PIN, if allowed) before a password is used.
  biometricProtected,

  /// Your own [VaultStorageAdapter].
  custom,
}

/// How saved logins are shown to the user.
enum VaultDisplayMode {
  /// A floating card attached to the text field.
  overlay,

  /// A sheet that slides up from the bottom of the screen.
  bottomSheet,

  /// [bottomSheet] on narrow screens and [overlay] on wider ones.
  adaptive,
}

/// How to ask the user whether to save a login.
enum VaultSavePrompt {
  /// A floating card at the top of the screen, like Chrome's.
  banner,

  /// A sheet that slides up from the bottom of the screen.
  bottomSheet,

  /// A dialog in the middle of the screen.
  dialog,

  /// No question: save right away.
  silent,
}

/// What happened after a save prompt.
enum VaultSaveResult {
  /// The login was saved or updated.
  saved,

  /// The same login was already saved, so the user was not asked.
  unchanged,

  /// The user chose "Never" for this domain, now or earlier.
  never,

  /// The user closed the prompt, or it timed out.
  dismissed,
}

/// Storage and security settings for a vault.
class VaultSecurityConfig {
  /// Uses encrypted device storage. This is the default.
  ///
  /// Set [authenticateOnReveal] to ask for a biometric check before a
  /// password is shown in the password manager.
  const VaultSecurityConfig.encrypted({
    this.namespace = 'default',
    this.authenticateOnReveal = false,
    this.authenticator = const LocalVaultAuthenticator(),
    this.authenticationReason = defaultReason,
  }) : mode = StorageMode.encrypted,
       adapter = null,
       authenticateOnFill = false;

  /// Uses encrypted device storage and asks for a biometric check before a
  /// password is filled in or shown.
  const VaultSecurityConfig.biometricProtected({
    this.namespace = 'default',
    this.authenticator = const LocalVaultAuthenticator(),
    this.authenticationReason = defaultReason,
  }) : mode = StorageMode.biometricProtected,
       adapter = null,
       authenticateOnFill = true,
       authenticateOnReveal = true;

  /// Uses your own [adapter]. Its data is only as safe as you make it.
  const VaultSecurityConfig.custom({
    required VaultStorageAdapter this.adapter,
    this.authenticateOnFill = false,
    this.authenticateOnReveal = false,
    this.authenticator = const LocalVaultAuthenticator(),
    this.authenticationReason = defaultReason,
  }) : mode = StorageMode.custom,
       namespace = 'default';

  /// The default message in the biometric prompt.
  static const String defaultReason = 'Verify it\'s you to use this password';

  /// The storage mode.
  final StorageMode mode;

  /// Keeps separate vaults apart in encrypted storage. Not used by
  /// [StorageMode.custom].
  final String namespace;

  /// The custom storage, or null for the built-in modes.
  final VaultStorageAdapter? adapter;

  /// Whether the user must be verified before a password is filled in.
  final bool authenticateOnFill;

  /// Whether the user must be verified before a password is shown in the
  /// password manager.
  final bool authenticateOnReveal;

  /// Runs the biometric check.
  final VaultAuthenticator authenticator;

  /// The message shown in the biometric prompt.
  final String authenticationReason;

  /// Returns the storage these settings describe.
  VaultStorageAdapter createStorage() =>
      adapter ?? SecureVaultStorage(namespace: namespace);
}
