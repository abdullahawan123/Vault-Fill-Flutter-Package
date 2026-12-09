import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'controllers/vault_fill_controller.dart';
import 'models/domain.dart';
import 'models/vault_config.dart';
import 'models/vault_credential.dart';
import 'models/vault_theme.dart';
import 'platform/vault_platform.dart';
import 'shared_vault.dart';
import 'storage/secure_vault_storage.dart';
import 'storage/vault_storage_adapter.dart';
import 'widgets/vault_fill_theme.dart';
import 'widgets/vault_manager_sheet.dart';
import 'widgets/vault_save_banner.dart';

/// Short, one-call access to the vault.
abstract final class VaultFill {
  static bool _warnedEarly = false;

  /// Whether [initialize] has set up the shared controller.
  static bool get isInitialized => sharedVault.value?.isDisposed == false;

  /// The shared vault, used wherever you do not pass your own controller.
  ///
  /// Call [initialize] first. In debug mode, reading this before then throws
  /// a [StateError], so that a vault with weaker settings is never created
  /// by accident. In release mode, an encrypted vault is created and the
  /// mistake is reported once to [FlutterError.reportError].
  static VaultFillController get controller {
    final current = sharedVault.value;
    if (current != null && !current.isDisposed) return current;
    const message =
        'VaultFill.controller was used before VaultFill.initialize(). Call '
        '`await VaultFill.initialize(...)` before runApp, or pass a '
        'controller to each vault_fill widget and method.';
    if (kDebugMode) throw StateError(message);
    if (!_warnedEarly) {
      _warnedEarly = true;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: StateError(message),
          library: 'vault_fill',
        ),
      );
    }
    return sharedVault.value = VaultFillController();
  }

  /// Sets up the shared controller and loads saved logins.
  ///
  /// Call it before `runApp`. Calling it again with the same [security]
  /// does nothing. With different settings, the old controller is replaced
  /// and disposed, and every `VaultFillGroup` and `VaultManagerSheet` that
  /// uses the shared controller switches to the new one.
  ///
  /// When the saved logins are damaged, [onCorrupted] decides whether to
  /// throw a [VaultStorageException] or to start with an empty vault.
  ///
  /// Set [clearOnReinstall] to delete logins that survived the app being
  /// deleted and installed again. iOS keeps Keychain data after an app is
  /// deleted, and Android can restore it from a backup. A marker is kept
  /// outside the encrypted storage; when it is missing, this vault is
  /// cleared once. Turning this on in an update of an existing app also
  /// clears logins saved by earlier versions once.
  static Future<void> initialize({
    VaultSecurityConfig security = const VaultSecurityConfig.encrypted(),
    VaultOnCorrupted onCorrupted = VaultOnCorrupted.throwError,
    bool clearOnReinstall = false,
  }) async {
    final old = sharedVault.value;
    final VaultFillController vault;
    if (old != null && !old.isDisposed && old.security == security) {
      vault = old;
    } else {
      vault = VaultFillController(security: security);
      sharedVault.value = vault;
      old?.dispose();
    }
    if (clearOnReinstall) await _clearIfReinstalled(vault);
    try {
      await vault.ensureLoaded();
    } on VaultStorageException catch (error) {
      if (!error.isCorrupted || onCorrupted == VaultOnCorrupted.throwError) {
        rethrow;
      }
      await vault.resetCorrupted();
    }
  }

  static Future<void> _clearIfReinstalled(VaultFillController vault) async {
    final storage = vault.storage;
    if (storage is! SecureVaultStorage) return;
    final marked = await VaultPlatform.hasInstallMarker(storage.namespace);
    if (marked != false) return;
    await vault.resetCorrupted();
    await VaultPlatform.setInstallMarker(storage.namespace);
  }

  /// Deletes all of the vault's data, even when it cannot be read.
  ///
  /// Use it after a [VaultStorageException] whose `isCorrupted` is true.
  static Future<void> resetCorruptedVault({VaultFillController? controller}) =>
      (controller ?? VaultFill.controller).resetCorrupted();

  /// Saves a login without asking the user, and returns it without its
  /// password.
  ///
  /// An existing login for the same domain and username is updated. A
  /// [displayName] replaces the saved one; null keeps it.
  static Future<VaultCredential> save({
    required String domain,
    required String username,
    required String password,
    String? displayName,
    VaultFillController? controller,
  }) => (controller ?? VaultFill.controller).save(
    domain: domain,
    username: username,
    password: password,
    displayName: displayName,
  );

  /// Asks the user whether to save a login. Call it after a successful login.
  ///
  /// The user is not asked if the same login is already saved, or if they
  /// chose "Never" for this domain. [VaultSavePrompt.silent] also respects
  /// "Never", unless [ignoreNever] is true.
  ///
  /// If a check is needed before filling and this device cannot run it,
  /// nothing is saved and [VaultSaveResult.authenticationUnavailable] is
  /// returned.
  ///
  /// Everything needed from [context] is read before the first wait, so you
  /// can leave the login screen right away without awaiting the result.
  /// The banner closes by itself after [duration].
  ///
  /// Throws an [ArgumentError] if the domain, username or password is empty.
  static Future<VaultSaveResult> promptToSave(
    BuildContext context, {
    required String domain,
    required String username,
    required String password,
    String? displayName,
    VaultSavePrompt prompt = VaultSavePrompt.banner,
    VaultThemeMode? themeMode,
    VaultPalette? palette,
    Duration duration = const Duration(seconds: 12),
    bool ignoreNever = false,
    VaultFillController? controller,
  }) async {
    checkVaultLogin(domain: domain, username: username, password: password);
    final vault = controller ?? VaultFill.controller;
    final navigator = prompt == VaultSavePrompt.silent
        ? null
        : Navigator.of(context, rootNavigator: true);
    final colors = VaultFillTheme.paletteOf(
      context,
      palette: palette,
      themeMode: themeMode,
    );
    final strings = VaultFillTheme.stringsOf(context);

    final matches = await vault.matchesSaved(
      domain: domain,
      username: username,
      password: password,
    );
    if (matches ?? false) {
      await vault.markUsed(
        VaultCredential(domain: domain, username: username, password: ''),
      );
      return VaultSaveResult.unchanged;
    }
    if (!ignoreNever && await vault.isBlocked(domain)) {
      return VaultSaveResult.never;
    }
    if (!await vault.canFill()) {
      return VaultSaveResult.authenticationUnavailable;
    }

    if (navigator != null) {
      if (!navigator.mounted) return VaultSaveResult.dismissed;
      final choice = await showVaultSavePrompt(
        navigator: navigator,
        prompt: prompt,
        username: username.trim(),
        domain: VaultCredential.normalizeDomain(domain),
        isUpdate: matches != null,
        palette: colors,
        strings: strings,
        duration: duration,
      );
      if (choice == VaultSaveResult.never) await vault.block(domain);
      if (choice != VaultSaveResult.saved) return choice;
    }

    await vault.save(
      domain: domain,
      username: username,
      password: password,
      displayName: displayName,
    );
    return VaultSaveResult.saved;
  }

  /// Deletes the saved login for [domain] and [username], if there is one.
  ///
  /// Returns whether a login was deleted. On a shared device, call it when
  /// someone signs out so the next person can't fill in their login.
  static Future<bool> forget({
    required String domain,
    required String username,
    VaultFillController? controller,
  }) => (controller ?? VaultFill.controller).forget(
    domain: domain,
    username: username,
  );

  /// Deletes every saved login in the vault.
  ///
  /// The user's "Never" choices are deleted too, unless [keepNeverChoices] is
  /// true.
  static Future<void> clear({
    bool keepNeverChoices = false,
    VaultFillController? controller,
  }) => (controller ?? VaultFill.controller).clear(
    keepNeverChoices: keepNeverChoices,
  );

  /// Opens the password manager.
  static Future<void> showManager(
    BuildContext context, {
    VaultThemeMode? themeMode,
    VaultPalette? palette,
    String? domain,
    VaultFillController? controller,
  }) => VaultManagerSheet.show(
    context,
    themeMode: themeMode,
    palette: palette,
    domain: domain,
    controller: controller,
  );
}
