import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../controllers/vault_fill_controller.dart';
import '../models/vault_config.dart';
import '../models/vault_credential.dart';
import '../models/vault_theme.dart';
import '../security/vault_authenticator.dart';
import '../vault_fill_api.dart';
import 'vault_manager_sheet.dart';

/// Links a username field and a password field, so that choosing a saved login
/// fills in both.
///
/// Put `VaultFillField`s anywhere below this widget.
class VaultFillGroup extends StatefulWidget {
  /// Creates a group.
  const VaultFillGroup({
    super.key,
    required this.domain,
    required this.usernameController,
    required this.passwordController,
    required this.child,
    this.controller,
    this.themeMode = VaultThemeMode.dark,
    this.style = const VaultDropdownStyle(),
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

  /// The vault to use. Defaults to [VaultFill.controller].
  final VaultFillController? controller;

  /// The color theme.
  final VaultThemeMode themeMode;

  /// The look of the dropdown.
  final VaultDropdownStyle style;

  /// Whether to use a floating card or a bottom sheet.
  final VaultDisplayMode displayMode;

  /// Below this screen width, [VaultDisplayMode.adaptive] uses a bottom sheet.
  final double compactBreakpoint;

  /// Called after both fields are filled in.
  final ValueChanged<VaultCredential>? onAutofillComplete;

  /// Called when a required biometric check does not pass.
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

  /// The vault this group uses.
  VaultFillController get vault => widget.controller ?? VaultFill.controller;

  /// Whether a login is being filled in right now.
  bool get isFilling => _filling;

  /// The colors this group uses.
  VaultPalette resolvePalette(BuildContext context) =>
      widget.style.palette ?? VaultPalette.resolve(context, widget.themeMode);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(VaultFillGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await vault.ensureLoaded();
    } catch (error, stackTrace) {
      _report(error, stackTrace);
    }
  }

  /// Fills both fields with [credential].
  ///
  /// Returns false if a required check did not pass, the login is gone, or
  /// storage failed.
  Future<bool> fill(VaultCredential credential) async {
    if (_filling) return false;
    _filling = true;
    final source = vault;
    try {
      final full = await source.unlock(credential);
      if (!mounted) return false;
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
      } catch (error, stackTrace) {
        // The fields are already filled, so this is not a failed fill.
        _report(error, stackTrace);
      }
      if (mounted) widget.onAutofillComplete?.call(full);
      return true;
    } catch (error, stackTrace) {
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
        themeMode: widget.themeMode,
        palette: widget.style.palette,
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
  Widget build(BuildContext context) =>
      _GroupScope(state: this, config: widget, child: widget.child);
}

class _GroupScope extends InheritedWidget {
  const _GroupScope({
    required this.state,
    required this.config,
    required super.child,
  });

  final VaultFillGroupState state;
  final VaultFillGroup config;

  @override
  bool updateShouldNotify(_GroupScope oldWidget) =>
      oldWidget.config != config || oldWidget.state != state;
}
