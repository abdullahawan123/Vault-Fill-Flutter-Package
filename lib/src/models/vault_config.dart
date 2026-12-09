import 'package:flutter/foundation.dart';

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

  /// No question: save right away, unless the user chose "Never".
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

  /// Nothing was saved, because a check is needed before filling and this
  /// device cannot run it. For example, it has no screen lock.
  authenticationUnavailable,
}

/// What `VaultFill.initialize` does when the saved logins are damaged.
enum VaultOnCorrupted {
  /// Throws a `VaultStorageException` with `isCorrupted` set. Call
  /// `VaultFill.resetCorruptedVault` to start again.
  throwError,

  /// Deletes this vault's data and starts with an empty vault.
  resetSilently,
}

bool get _isPlatformSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

bool _warnedUnsupported = false;

/// Storage and security settings for a vault.
@immutable
class VaultSecurityConfig {
  /// Uses encrypted device storage. This is the default.
  ///
  /// Set [authenticateOnFill] to ask for a check before a password is filled
  /// in, and [authenticateOnReveal] to ask before one is shown in the
  /// password manager.
  const VaultSecurityConfig.encrypted({
    this.namespace = 'default',
    this.authenticateOnFill = false,
    this.authenticateOnReveal = false,
    this.authenticator = const LocalVaultAuthenticator(),
    this.authenticationReason,
    this.protectRevealedPasswords = true,
  }) : mode = StorageMode.encrypted,
       adapter = null;

  /// Uses encrypted device storage and asks for a check before a password is
  /// filled in or shown.
  const VaultSecurityConfig.biometricProtected({
    this.namespace = 'default',
    this.authenticator = const LocalVaultAuthenticator(),
    this.authenticationReason,
    this.protectRevealedPasswords = true,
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
    this.authenticationReason,
    this.protectRevealedPasswords = true,
  }) : mode = StorageMode.custom,
       namespace = 'default';

  /// The English message in the check prompt when no other is given.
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

  /// Runs the check.
  final VaultAuthenticator authenticator;

  /// The message shown in the check prompt.
  ///
  /// When null or blank, `VaultFillStrings.authenticationReason` is used,
  /// which is [defaultReason] unless you translate it.
  final String? authenticationReason;

  /// Whether to block screenshots and screen recording while a password is
  /// shown in the password manager.
  ///
  /// On Android, the window is marked secure. On iOS, shown passwords are
  /// hidden while the screen is recorded or mirrored, and after a
  /// screenshot.
  final bool protectRevealedPasswords;

  /// Returns the storage these settings describe.
  ///
  /// On platforms other than Android and iOS, the built-in modes use
  /// [InMemoryVaultStorage], so nothing is kept after the app closes.
  VaultStorageAdapter createStorage() {
    final custom = adapter;
    if (custom != null) return custom;
    if (_isPlatformSupported) return SecureVaultStorage(namespace: namespace);
    if (!_warnedUnsupported) {
      _warnedUnsupported = true;
      debugPrint(
        'vault_fill: encrypted storage is only available on Android and iOS. '
        'Saved logins are kept in memory on this platform.',
      );
    }
    return InMemoryVaultStorage();
  }

  /// Returns the check message: [authenticationReason] if set, otherwise
  /// [fallback], otherwise [defaultReason].
  String reasonOr(String? fallback) {
    for (final text in [authenticationReason, fallback]) {
      if (text != null && text.trim().isNotEmpty) return text;
    }
    return defaultReason;
  }

  @override
  bool operator ==(Object other) =>
      other is VaultSecurityConfig &&
      other.mode == mode &&
      other.namespace == namespace &&
      identical(other.adapter, adapter) &&
      other.authenticateOnFill == authenticateOnFill &&
      other.authenticateOnReveal == authenticateOnReveal &&
      other.authenticator == authenticator &&
      other.authenticationReason == authenticationReason &&
      other.protectRevealedPasswords == protectRevealedPasswords;

  @override
  int get hashCode => Object.hash(
    mode,
    namespace,
    adapter == null ? null : identityHashCode(adapter),
    authenticateOnFill,
    authenticateOnReveal,
    authenticator,
    authenticationReason,
    protectRevealedPasswords,
  );
}
