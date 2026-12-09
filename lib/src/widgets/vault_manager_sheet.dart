import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../controllers/vault_fill_controller.dart';
import '../models/vault_credential.dart';
import '../models/vault_strings.dart';
import '../models/vault_theme.dart';
import '../platform/vault_platform.dart';
import '../security/vault_authenticator.dart';
import '../shared_vault.dart';
import '../vault_fill_api.dart';
import 'chrome_dropdown_overlay.dart';
import 'vault_fill_theme.dart';

/// A list of saved logins that the user can copy, reveal and delete.
///
/// Open it with [show], or place it in your own screen.
///
/// Only usernames can be copied; passwords never reach the clipboard.
/// Shown passwords are hidden again when the app leaves the foreground,
/// and, when [VaultSecurityConfig.protectRevealedPasswords] is on, they are
/// kept out of screenshots and recordings.
class VaultManagerSheet extends StatefulWidget {
  /// Creates the list.
  const VaultManagerSheet({
    super.key,
    this.controller,
    this.themeMode,
    this.palette,
    this.domain,
    this.scrollController,
  });

  /// The vault to show. Defaults to [VaultFill.controller], and follows it
  /// when [VaultFill.initialize] replaces it.
  final VaultFillController? controller;

  /// The color theme. When null, the nearest [VaultFillTheme] decides, and
  /// otherwise [VaultThemeMode.app].
  final VaultThemeMode? themeMode;

  /// Exact colors. Wins over [themeMode].
  final VaultPalette? palette;

  /// Shows only this domain's logins. When null, all logins are shown.
  final String? domain;

  /// Scrolls the list.
  final ScrollController? scrollController;

  /// Opens the password manager as a bottom sheet.
  static Future<void> show(
    BuildContext context, {
    VaultFillController? controller,
    VaultThemeMode? themeMode,
    VaultPalette? palette,
    String? domain,
  }) {
    final colors = VaultFillTheme.paletteOf(
      context,
      palette: palette,
      themeMode: themeMode,
    );
    final theme = VaultFillTheme.maybeOf(context);
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      clipBehavior: Clip.antiAlias,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.95,
        builder: (context, scrollController) {
          final sheet = VaultManagerSheet(
            controller: controller,
            palette: colors,
            domain: domain,
            scrollController: scrollController,
          );
          if (theme == null) return sheet;
          return VaultFillTheme(
            themeMode: theme.themeMode,
            palette: theme.palette,
            style: theme.style,
            strings: theme.strings,
            child: sheet,
          );
        },
      ),
    );
  }

  @override
  State<VaultManagerSheet> createState() => _VaultManagerSheetState();
}

class _VaultManagerSheetState extends State<VaultManagerSheet>
    with WidgetsBindingObserver {
  final Map<String, String> _revealed = {};
  String? _confirmingDelete;
  String? _message;
  Timer? _messageTimer;
  bool _secure = false;
  VaultFillController? _listened;

  VaultFillController get _vault => widget.controller ?? VaultFill.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sharedVault.addListener(_onVaultSwitched);
    VaultPlatform.addCaptureListener(_hideAll);
    _attach();
  }

  @override
  void didUpdateWidget(VaultManagerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _attach();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sharedVault.removeListener(_onVaultSwitched);
    VaultPlatform.removeCaptureListener(_hideAll);
    _listened?.removeListener(_onVaultChanged);
    _messageTimer?.cancel();
    _revealed.clear();
    _setSecure(false);
    super.dispose();
  }

  void _onVaultSwitched() {
    if (widget.controller == null && mounted) setState(_attach);
  }

  void _attach() {
    final vault = _vault;
    if (identical(vault, _listened)) return;
    _listened?.removeListener(_onVaultChanged);
    _listened = vault..addListener(_onVaultChanged);
    _revealed.clear();
    _confirmingDelete = null;
    _setSecure(false);
    unawaited(_try(vault.ensureLoaded));
  }

  void _onVaultChanged() {
    if (!mounted) return;
    final ids = {for (final item in _vault.credentials) item.id};
    _revealed.removeWhere((id, _) => !ids.contains(id));
    if (_revealed.isEmpty) _setSecure(false);
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _hideAll();
  }

  void _hideAll() {
    if (!mounted || _revealed.isEmpty) return;
    setState(_revealed.clear);
    _setSecure(false);
  }

  void _setSecure(bool on) {
    final want = on && _vault.security.protectRevealedPasswords;
    if (want == _secure) return;
    _secure = want;
    unawaited(VaultPlatform.requestSecure(want));
  }

  VaultFillStrings get _strings => VaultFillTheme.stringsOf(context);

  VaultPalette get _palette => VaultFillTheme.paletteOf(
    context,
    palette: widget.palette,
    themeMode: widget.themeMode,
  );

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      if (mounted) _say(_strings.somethingWentWrong);
    }
  }

  void _say(String message) {
    if (!mounted) return;
    _messageTimer?.cancel();
    setState(() => _message = message);
    _messageTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _message = null);
    });
  }

  Future<void> _toggleReveal(VaultCredential item) => _try(() async {
    if (_revealed.containsKey(item.id)) {
      setState(() => _revealed.remove(item.id));
      if (_revealed.isEmpty) _setSecure(false);
      return;
    }
    final strings = _strings;
    final vault = _vault;
    final full = await vault.reveal(item, reason: strings.authenticationReason);
    if (!mounted || !identical(vault, _vault)) return;
    if (full == null) {
      _say(
        vault.lastAuthResult == VaultAuthResult.unavailable
            ? strings.authenticationUnavailable
            : strings.passwordNotShown,
      );
      return;
    }
    if (vault.security.protectRevealedPasswords &&
        await VaultPlatform.isCaptured()) {
      if (mounted) _say(strings.passwordNotShown);
      return;
    }
    if (!mounted) return;
    _setSecure(true);
    setState(() => _revealed[item.id] = full.password);
  });

  Future<void> _copy(VaultCredential item) => _try(() async {
    final strings = _strings;
    await VaultPlatform.copySensitive(item.username);
    _say(strings.copied(item.username));
  });

  Future<void> _delete(VaultCredential item) => _try(() async {
    final strings = _strings;
    await _vault.delete(item);
    _revealed.remove(item.id);
    _confirmingDelete = null;
    _say(strings.deleted(item.username));
  });

  @override
  Widget build(BuildContext context) {
    final palette = _palette;
    return Theme(
      data: palette.toThemeData(),
      child: Material(
        color: palette.surface,
        child: _buildContent(palette, _strings),
      ),
    );
  }

  Widget _buildContent(VaultPalette palette, VaultFillStrings strings) {
    final vault = _vault;
    final domain = widget.domain;
    final site = domain == null
        ? null
        : VaultCredential.normalizeDomain(domain);
    final items = !vault.isLoaded
        ? const <VaultCredential>[]
        : site == null
        ? vault.credentials
        : vault.search(site);
    final blocked = [
      for (final item in vault.blockedDomains)
        if (site == null || item == site) item,
    ]..sort();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  strings.savedPasswords,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: palette.onSurface,
                  ),
                ),
              ),
              if (Navigator.canPop(context))
                IconButton(
                  tooltip: strings.close,
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: widget.scrollController,
            children: [
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    vault.isLoaded ? strings.noSavedPasswords : strings.loading,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.muted),
                  ),
                ),
              for (final item in items) _buildItem(item, palette, strings),
              if (blocked.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                  child: Text(
                    strings.neverSaved,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: palette.muted,
                    ),
                  ),
                ),
              for (final item in blocked)
                ListTile(
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 20,
                    end: 8,
                  ),
                  title: Text(item),
                  trailing: IconButton(
                    tooltip: strings.allowSaving(item),
                    onPressed: () => _try(() => vault.unblock(item)),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ),
            ],
          ),
        ),
        if (_message case final message?)
          Semantics(
            liveRegion: true,
            child: Container(
              width: double.infinity,
              color: palette.highlight,
              padding: const EdgeInsets.all(14),
              child: SafeArea(
                top: false,
                child: Text(
                  message,
                  style: TextStyle(color: palette.onSurface),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildItem(
    VaultCredential item,
    VaultPalette palette,
    VaultFillStrings strings,
  ) {
    final password = _revealed[item.id];
    final confirming = _confirmingDelete == item.id;
    final passwordStyle = TextStyle(fontSize: 13, color: palette.muted);
    return Padding(
      key: ValueKey('vault-manager-${item.id}'),
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 8),
      child: Column(
        children: [
          Row(
            children: [
              VaultGlobeIcon(palette: palette),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.username,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: palette.onSurface,
                      ),
                    ),
                    Text(
                      item.displayName == null
                          ? item.domain
                          : '${item.displayName} · ${item.domain}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: palette.muted),
                    ),
                    if (password == null)
                      Semantics(
                        label: strings.passwordHidden,
                        excludeSemantics: true,
                        child: Text(kVaultPasswordMask, style: passwordStyle),
                      )
                    else
                      Text(password, style: passwordStyle),
                  ],
                ),
              ),
              IconButton(
                tooltip: strings.copyUsername(item.username),
                onPressed: () => _copy(item),
                icon: const Icon(Icons.copy, size: 20),
              ),
              IconButton(
                tooltip: password == null
                    ? strings.showPassword
                    : strings.hidePassword,
                onPressed: () => _toggleReveal(item),
                icon: Icon(
                  password == null ? Icons.visibility : Icons.visibility_off,
                  size: 20,
                ),
              ),
              IconButton(
                tooltip: strings.deleteLogin(item.username),
                onPressed: () => setState(() => _confirmingDelete = item.id),
                icon: const Icon(Icons.delete_outline, size: 20),
              ),
            ],
          ),
          if (confirming)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    strings.deleteConfirmation,
                    style: TextStyle(color: palette.onSurface),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _confirmingDelete = null),
                  child: Text(strings.cancel),
                ),
                TextButton(
                  onPressed: () => _delete(item),
                  child: Text(strings.delete),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
