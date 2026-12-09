import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../controllers/vault_fill_controller.dart';
import '../models/vault_config.dart';
import '../models/vault_credential.dart';
import '../models/vault_theme.dart';
import '../security/vault_authenticator.dart';
import '../shared_vault.dart';
import '../vault_fill_api.dart';
import 'vault_fill_theme.dart';
import 'vault_manager_sheet.dart';

/// Links a username field and a password field, so that choosing a saved login
/// fills in both.
///
/// Put `VaultFillField`s anywhere below this widget.
class VaultFillGroup extends StatefulWidget {
  /// Creates a group.
  ///
  /// [domain] must name a site or app; see
  /// [VaultCredential.normalizeDomain].
  const VaultFillGroup({
    super.key,
    required this.domain,
    required this.usernameController,
    required this.passwordController,
    required this.child,
    this.controller,
    this.themeMode,
    this.style,
    this.displayMode = VaultDisplayMode.overlay,
    this.compactBreakpoint = 600,
    this.onAutofillComplete,
    this.onAuthenticationFailed,
    this.onError,
    this.onManagePasswords,
  });

  /// The site or app whose logins are offered.
  final String domain;

  /// The text of the email, username or ID field.
  final TextEditingController usernameController;

  /// The text of the password field.
  final TextEditingController passwordController;

  /// The widgets that contain the fields.
  final Widget child;

  /// The vault to use. Defaults to [VaultFill.controller], and follows it
  /// when [VaultFill.initialize] replaces it.
  final VaultFillController? controller;

  /// The color theme. When null, the nearest [VaultFillTheme] decides, and
  /// otherwise [VaultThemeMode.app].
  final VaultThemeMode? themeMode;

  /// The look of the list. When null, the nearest [VaultFillTheme]'s style
  /// is used.
  final VaultDropdownStyle? style;

  /// Whether to use a floating card or a bottom sheet.
  final VaultDisplayMode displayMode;

  /// Below this screen width, [VaultDisplayMode.adaptive] uses a bottom sheet.
  final double compactBreakpoint;

  /// Called after both fields are filled in, with the login **without** its
  /// password. The password is already in [passwordController].
  ///
  /// Filling sets the controllers' text directly, so `TextField.onChanged`
  /// is not called. Listen to the controllers, or use this callback.
  final ValueChanged<VaultCredential>? onAutofillComplete;

  /// Called when a required check does not pass.
  final ValueChanged<VaultAuthResult>? onAuthenticationFailed;

  /// Called when storage fails. When null, the error goes to
  /// [FlutterError.reportError].
  final void Function(Object error, StackTrace stackTrace)? onError;

  /// Replaces the built-in password manager.
  final VoidCallback? onManagePasswords;

  /// Returns the group above [context].
  static VaultFillGroupState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_GroupScope>();
    if (scope == null) {
      throw FlutterError(
        'No VaultFillGroup found.\n'
        'Put a VaultFillGroup above this VaultFillField.',
      );
    }
    return scope.state;
  }

  @override
  State<VaultFillGroup> createState() => VaultFillGroupState();
}

/// The state of a [VaultFillGroup]. Get it with [VaultFillGroup.of].
class VaultFillGroupState extends State<VaultFillGroup> {
  bool _filling = false;
  VaultFillController? _loadedVault;

  /// The vault this group uses.
  VaultFillController get vault => widget.controller ?? VaultFill.controller;

  /// Whether a login is being filled in right now.
  bool get isFilling => _filling;

  /// The colors this group uses.
  VaultPalette resolvePalette(BuildContext context) => VaultFillTheme.paletteOf(
    context,
    palette: widget.style?.palette,
    themeMode: widget.themeMode,
  );

  /// The list style this group uses.
  VaultDropdownStyle resolveStyle(BuildContext context) =>
      VaultFillTheme.styleOf(context, widget.style);

  @override
  void initState() {
    super.initState();
    sharedVault.addListener(_onSharedVaultChanged);
    _load();
  }

  @override
  void didUpdateWidget(VaultFillGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  @override
  void dispose() {
    sharedVault.removeListener(_onSharedVaultChanged);
    super.dispose();
  }

  void _onSharedVaultChanged() {
    if (widget.controller != null || !mounted) return;
    setState(_load);
  }

  void _load() {
    final current = vault;
    if (identical(current, _loadedVault)) return;
    _loadedVault = current;
    unawaited(_ensureLoaded(current));
  }

  Future<void> _ensureLoaded(VaultFillController current) async {
    try {
      if (!current.isDisposed) await current.ensureLoaded();
    } on Object catch (error, stackTrace) {
      _report(error, stackTrace);
    }
  }

  /// Fills both fields with [credential].
  ///
  /// Returns false if a required check did not pass, the login is gone,
  /// storage failed, or another fill is still running.
  Future<bool> fill(VaultCredential credential) async {
    if (_filling) return false;
    _filling = true;
    final source = vault;
    final reason = VaultFillTheme.stringsOf(context).authenticationReason;
    try {
      final full = await source.unlock(credential, reason: reason);
      if (!mounted || !identical(source, vault)) return false;
      if (full == null) {
        final result = source.lastAuthResult;
        if (result != null && result != VaultAuthResult.success) {
          widget.onAuthenticationFailed?.call(result);
        }
        return false;
      }
      _setText(widget.usernameController, full.username);
      _setText(widget.passwordController, full.password);
      try {
        await source.markUsed(full);
      } on Object catch (error, stackTrace) {
        _report(error, stackTrace);
      }
      if (mounted) widget.onAutofillComplete?.call(full.withoutPassword());
      return true;
    } on Object catch (error, stackTrace) {
      _report(error, stackTrace);
      return false;
    } finally {
      _filling = false;
    }
  }

  void _setText(TextEditingController controller, String text) =>
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );

  /// Opens the password manager.
  void openManager() {
    final custom = widget.onManagePasswords;
    if (custom != null) return custom();
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(
      VaultManagerSheet.show(
        context,
        controller: vault,
        palette: resolvePalette(context),
      ),
    );
  }

  void _report(Object error, StackTrace stackTrace) {
    final handler = mounted ? widget.onError : null;
    if (handler != null) return handler(error, stackTrace);
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'vault_fill',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    assert(
      VaultCredential.normalizeDomain(widget.domain).isNotEmpty,
      'VaultFillGroup.domain "${widget.domain}" does not name a site or app. '
      'Use a domain such as "example.com" or an app ID.',
    );
    assert(
      Localizations.maybeLocaleOf(context) == null ||
          Localizations.of<MaterialLocalizations>(
                context,
                MaterialLocalizations,
              ) !=
              null,
      'vault_fill needs an app built with package:material_ui. This app\'s '
      'MaterialApp or localizations come from package:flutter/material.dart, '
      'so the password manager, prompts and theme colors will not work. '
      'Import package:material_ui/material_ui.dart in place of '
      'package:flutter/material.dart.',
    );
    return _GroupScope(
      state: this,
      config: widget,
      vault: vault,
      child: widget.child,
    );
  }
}

class _GroupScope extends InheritedWidget {
  const _GroupScope({
    required this.state,
    required this.config,
    required this.vault,
    required super.child,
  });

  final VaultFillGroupState state;
  final VaultFillGroup config;
  final VaultFillController vault;

  @override
  bool updateShouldNotify(_GroupScope oldWidget) =>
      oldWidget.config != config ||
      oldWidget.state != state ||
      !identical(oldWidget.vault, vault);
}
