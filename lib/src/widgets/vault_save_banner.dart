import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/vault_config.dart';
import '../models/vault_credential.dart';
import '../models/vault_strings.dart';
import '../models/vault_theme.dart';
import 'chrome_dropdown_overlay.dart';

void Function()? _closeCurrentBanner;

/// Shows a save prompt and returns the user's choice.
Future<VaultSaveResult> showVaultSavePrompt({
  required NavigatorState navigator,
  required VaultSavePrompt prompt,
  required String username,
  required String domain,
  required bool isUpdate,
  required VaultPalette palette,
  required VaultFillStrings strings,
  required Duration duration,
}) async {
  Widget card(ValueChanged<VaultSaveResult> onChoice) => VaultSaveCard(
    username: username,
    domain: domain,
    isUpdate: isUpdate,
    palette: palette,
    strings: strings,
    onChoice: onChoice,
  );
  final context = navigator.context;

  switch (prompt) {
    case VaultSavePrompt.silent:
      return VaultSaveResult.saved;
    case VaultSavePrompt.dialog:
      return await showDialog<VaultSaveResult>(
            context: context,
            builder: (context) => Dialog(
              backgroundColor: palette.surface,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: card((choice) => Navigator.pop(context, choice)),
              ),
            ),
          ) ??
          VaultSaveResult.dismissed;
    case VaultSavePrompt.bottomSheet:
      return await showModalBottomSheet<VaultSaveResult>(
            context: context,
            backgroundColor: palette.surface,
            useSafeArea: true,
            isScrollControlled: true,
            builder: (context) => SafeArea(
              child: card((choice) => Navigator.pop(context, choice)),
            ),
          ) ??
          VaultSaveResult.dismissed;
    case VaultSavePrompt.banner:
      return _showBanner(navigator.overlay!, duration, card);
  }
}

Future<VaultSaveResult> _showBanner(
  OverlayState overlay,
  Duration duration,
  Widget Function(ValueChanged<VaultSaveResult>) card,
) {
  _closeCurrentBanner?.call();
  final completer = Completer<VaultSaveResult>();
  late final OverlayEntry entry;
  late final void Function() close;

  void finish(VaultSaveResult result) {
    if (completer.isCompleted) return;
    completer.complete(result);
    if (identical(_closeCurrentBanner, close)) _closeCurrentBanner = null;
    if (entry.mounted) entry.remove();
    entry.dispose();
  }

  close = () => finish(VaultSaveResult.dismissed);
  entry = OverlayEntry(
    builder: (context) => VaultSaveBanner(
      duration: duration,
      onTimeout: close,
      child: card(finish),
    ),
  );
  _closeCurrentBanner = close;
  overlay.insert(entry);
  return completer.future;
}

/// Slides its [child] in at the top of the screen and calls [onTimeout] later.
class VaultSaveBanner extends StatefulWidget {
  /// Creates a banner.
  const VaultSaveBanner({
    super.key,
    required this.duration,
    required this.onTimeout,
    required this.child,
  });

  /// How long the banner stays.
  final Duration duration;

  /// Called when [duration] is over.
  final VoidCallback onTimeout;

  /// The card to show.
  final Widget child;

  @override
  State<VaultSaveBanner> createState() => _VaultSaveBannerState();
}

class _VaultSaveBannerState extends State<VaultSaveBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, widget.onTimeout);
  }

  @override
  void dispose() {
    _timer.cancel();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: AlignmentDirectional.topEnd,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: FadeTransition(
            opacity: _animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, -0.2),
                end: Offset.zero,
              ).animate(CurveTween(curve: Curves.easeOut).animate(_animation)),
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Material(
                  elevation: 12,
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The "Save password?" question.
class VaultSaveCard extends StatelessWidget {
  /// Creates the card.
  const VaultSaveCard({
    super.key,
    required this.username,
    required this.domain,
    required this.isUpdate,
    required this.palette,
    required this.onChoice,
    this.strings = const VaultFillStrings(),
  });

  /// The username that would be saved.
  final String username;

  /// The domain that would be saved.
  final String domain;

  /// Whether a saved password would be replaced.
  final bool isUpdate;

  /// The colors.
  final VaultPalette palette;

  /// The text.
  final VaultFillStrings strings;

  /// Called with the user's choice.
  final ValueChanged<VaultSaveResult> onChoice;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 13, color: palette.muted);
    return Theme(
      data: palette.toThemeData(),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isUpdate
                          ? strings.updatePasswordTitle
                          : strings.savePasswordTitle,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: palette.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: strings.close,
                    onPressed: () => onChoice(VaultSaveResult.dismissed),
                    icon: Icon(Icons.close, size: 20, color: palette.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  VaultGlobeIcon(palette: palette),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: palette.onSurface,
                          ),
                        ),
                        Text(
                          domain,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                        Semantics(
                          label: strings.passwordHidden,
                          excludeSemantics: true,
                          child: Text(
                            kVaultPasswordMask,
                            maxLines: 1,
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: 8,
                  children: [
                    if (!isUpdate)
                      TextButton(
                        onPressed: () => onChoice(VaultSaveResult.never),
                        child: Text(strings.never),
                      ),
                    FilledButton(
                      onPressed: () => onChoice(VaultSaveResult.saved),
                      child: Text(isUpdate ? strings.update : strings.save),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
