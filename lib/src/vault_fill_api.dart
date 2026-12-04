import 'package:material_ui/material_ui.dart';

import 'controllers/vault_fill_controller.dart';
import 'models/vault_config.dart';
import 'models/vault_credential.dart';
import 'models/vault_theme.dart';
import 'widgets/vault_manager_sheet.dart';
import 'widgets/vault_save_banner.dart';

/// Short, one-call access to the vault.
abstract final class VaultFill {
  static VaultFillController? _controller;

  /// The shared controller, used wherever you do not pass your own.
  static VaultFillController get controller =>
      _controller ??= VaultFillController();

  /// Sets up the shared controller and loads saved logins.
  ///
  /// Call this before `runApp`. Without it, encrypted storage is used.
  static Future<void> initialize({
    VaultSecurityConfig security = const VaultSecurityConfig.encrypted(),
  }) {
    final controller = _controller = VaultFillController(security: security);
    return controller.ensureLoaded();
  }

  /// Saves a login without asking the user.
  ///
  /// An existing login for the same domain and username is updated.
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
  /// chose "Never" for this domain.
  ///
  /// You can move to another screen without waiting for the answer. The
  /// banner closes by itself after [duration].
  static Future<VaultSaveResult> promptToSave(
    BuildContext context, {
    required String domain,
    required String username,
    required String password,
    String? displayName,
    VaultSavePrompt prompt = VaultSavePrompt.banner,
    VaultThemeMode themeMode = VaultThemeMode.dark,
    VaultPalette? palette,
    Duration duration = const Duration(seconds: 12),
    VaultFillController? controller,
  }) async {
    final vault = controller ?? VaultFill.controller;
    // These outlive the login screen, so they are looked up before any wait.
    final navigator = prompt == VaultSavePrompt.silent
        ? null
        : Navigator.of(context, rootNavigator: true);
    final colors = palette ?? VaultPalette.resolve(context, themeMode);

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

    if (navigator != null) {
      if (await vault.isBlocked(domain)) return VaultSaveResult.never;
      if (!navigator.mounted) return VaultSaveResult.dismissed;
      final choice = await showVaultSavePrompt(
        navigator: navigator,
        prompt: prompt,
        username: username,
        domain: VaultCredential.normalizeDomain(domain),
        isUpdate: matches != null,
        palette: colors,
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

  /// Deletes every saved login on this device.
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
    VaultThemeMode themeMode = VaultThemeMode.dark,
    VaultPalette? palette,
    String? domain,
    VaultFillController? controller,
  }) => VaultManagerSheet.show(
    context,
    themeMode: themeMode,
    palette: palette,
    domain: domain,
    controller: controller ?? VaultFill.controller,
  );
}
