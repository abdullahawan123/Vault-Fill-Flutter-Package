import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/vault_fill_controller.dart';
import '../models/vault_credential.dart';
import '../models/vault_theme.dart';
import '../security/vault_authenticator.dart';
import '../vault_fill_api.dart';
import 'chrome_dropdown_overlay.dart';

/// A list of saved logins that the user can copy, reveal and delete.
///
/// Open it with [show], or place it in your own screen.
class VaultManagerSheet extends StatefulWidget {
  /// Creates the list.
  const VaultManagerSheet({
    super.key,
    this.controller,
    this.palette = VaultPalette.dark,
    this.domain,
    this.scrollController,
  });

  /// The vault to show. Defaults to [VaultFill.controller].
  final VaultFillController? controller;

  /// The colors.
  final VaultPalette palette;

  /// Shows only this domain's logins. When null, all logins are shown.
  final String? domain;

  /// Scrolls the list.
  final ScrollController? scrollController;

  /// Opens the password manager as a bottom sheet.
  static Future<void> show(
    BuildContext context, {
    VaultFillController? controller,
    VaultThemeMode themeMode = VaultThemeMode.dark,
    VaultPalette? palette,
    String? domain,
  }) {
    final colors = palette ?? VaultPalette.resolve(context, themeMode);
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
        builder: (context, scrollController) => VaultManagerSheet(
          controller: controller,
          palette: colors,
          domain: domain,
          scrollController: scrollController,
        ),
      ),
    );
  }

  @override
  State<VaultManagerSheet> createState() => _VaultManagerSheetState();
}

class _VaultManagerSheetState extends State<VaultManagerSheet>
    with WidgetsBindingObserver {
  // Passwords on screen now, by credential ID.
  final Map<String, String> _revealed = {};
  String? _confirmingDelete;
  String? _message;
  Timer? _messageTimer;

  VaultFillController get _vault => widget.controller ?? VaultFill.controller;
  VaultPalette get _palette => widget.palette;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_try(() => _vault.ensureLoaded()));
  }

  @override
  void didUpdateWidget(VaultManagerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _revealed.clear();
      unawaited(_try(() => _vault.ensureLoaded()));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Keeps passwords out of the app switcher. "inactive" is left alone
    // because the biometric prompt itself causes it.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      setState(_revealed.clear);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _messageTimer?.cancel();
    _revealed.clear();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      _say('Something went wrong. Please try again.');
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
      return;
    }
    final full = await _vault.reveal(item);
    if (!mounted) return;
    if (full != null) {
      setState(() => _revealed[item.id] = full.password);
    } else if (_vault.lastAuthResult == VaultAuthResult.unavailable) {
      _say('Screen lock or biometrics are not set up on this device.');
    } else {
      _say('The password could not be shown.');
    }
  });

  Future<void> _copy(VaultCredential item) => _try(() async {
    await Clipboard.setData(ClipboardData(text: item.username));
    _say('Copied ${item.username}');
  });

  Future<void> _delete(VaultCredential item) => _try(() async {
    await _vault.delete(item);
    _revealed.remove(item.id);
    _confirmingDelete = null;
    _say('Deleted ${item.username}');
  });

  @override
  Widget build(BuildContext context) => Theme(
    data: _palette.toThemeData(),
    child: Material(
      color: _palette.surface,
      child: ListenableBuilder(
        listenable: _vault,
        builder: (context, _) => _buildContent(),
      ),
    ),
  );

  Widget _buildContent() {
    final domain = widget.domain;
    final site = domain == null
        ? null
        : VaultCredential.normalizeDomain(domain);
    final items = site == null ? _vault.credentials : _vault.search(site);
    final blocked = [
      for (final item in _vault.blockedDomains)
        if (site == null || item == site) item,
    ]..sort();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Saved passwords',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: _palette.onSurface,
                  ),
                ),
              ),
              if (Navigator.canPop(context))
                IconButton(
                  tooltip: 'Close',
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
                    _vault.isLoaded ? 'No saved passwords yet' : 'Loading...',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _palette.muted),
                  ),
                ),
              for (final item in items) _buildItem(item),
              if (blocked.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                  child: Text(
                    'Never saved',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _palette.muted,
                    ),
                  ),
                ),
              for (final item in blocked)
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 20, right: 8),
                  title: Text(item),
                  trailing: IconButton(
                    tooltip: 'Allow saving for $item',
                    onPressed: () => _try(() => _vault.unblock(item)),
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
              color: _palette.highlight,
              padding: const EdgeInsets.all(14),
              child: SafeArea(
                top: false,
                child: Text(
                  message,
                  style: TextStyle(color: _palette.onSurface),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildItem(VaultCredential item) {
    final password = _revealed[item.id];
    final confirming = _confirmingDelete == item.id;
    return Padding(
      key: ValueKey('vault-manager-${item.id}'),
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      child: Column(
        children: [
          Row(
            children: [
              VaultGlobeIcon(palette: _palette),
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
                        color: _palette.onSurface,
                      ),
                    ),
                    Text(
                      item.displayName == null
                          ? item.domain
                          : '${item.displayName} · ${item.domain}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: _palette.muted),
                    ),
                    Text(
                      password ?? kVaultPasswordMask,
                      style: TextStyle(fontSize: 13, color: _palette.muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy ${item.username}',
                onPressed: () => _copy(item),
                icon: const Icon(Icons.copy, size: 20),
              ),
              IconButton(
                tooltip: password == null ? 'Show password' : 'Hide password',
                onPressed: () => _toggleReveal(item),
                icon: Icon(
                  password == null ? Icons.visibility : Icons.visibility_off,
                  size: 20,
                ),
              ),
              IconButton(
                tooltip: 'Delete ${item.username}',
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
                    'Delete this password?',
                    style: TextStyle(color: _palette.onSurface),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _confirmingDelete = null),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => _delete(item),
                  child: const Text('Delete'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
