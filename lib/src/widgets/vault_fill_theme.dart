import 'package:material_ui/material_ui.dart';

import '../models/vault_strings.dart';
import '../models/vault_theme.dart';

/// Sets vault_fill's colors, list style and text for everything below it.
///
/// Put it above `MaterialApp`'s home, or in `MaterialApp.builder`, so that
/// every login screen, save prompt and password manager uses it:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => VaultFillTheme(
///     palette: VaultPalette.fromColorScheme(Theme.of(context).colorScheme),
///     child: child!,
///   ),
/// )
/// ```
///
/// Settings passed straight to a widget or method win over these.
class VaultFillTheme extends InheritedWidget {
  /// Creates a theme.
  const VaultFillTheme({
    super.key,
    this.themeMode,
    this.palette,
    this.style,
    this.strings,
    required super.child,
  });

  /// Which colors to use when [palette] is null. Defaults to
  /// [VaultThemeMode.app].
  final VaultThemeMode? themeMode;

  /// Exact colors. Wins over [themeMode].
  final VaultPalette? palette;

  /// The look of the list of saved logins.
  final VaultDropdownStyle? style;

  /// The text, for translation.
  final VaultFillStrings? strings;

  /// The nearest theme above [context], or null.
  static VaultFillTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VaultFillTheme>();

  /// The strings for [context]: the nearest theme's, or English.
  static VaultFillStrings stringsOf(BuildContext context) =>
      maybeOf(context)?.strings ?? const VaultFillStrings();

  /// The colors for [context].
  ///
  /// [palette] wins, then [themeMode], then the nearest theme's palette and
  /// mode, then [VaultThemeMode.app].
  static VaultPalette paletteOf(
    BuildContext context, {
    VaultPalette? palette,
    VaultThemeMode? themeMode,
  }) {
    if (palette != null) return palette;
    if (themeMode != null) return VaultPalette.resolve(context, themeMode);
    final theme = maybeOf(context);
    return theme?.palette ??
        theme?.style?.palette ??
        VaultPalette.resolve(context, theme?.themeMode ?? VaultThemeMode.app);
  }

  /// The list style for [context]: [style], or the nearest theme's, or the
  /// default.
  static VaultDropdownStyle styleOf(
    BuildContext context, [
    VaultDropdownStyle? style,
  ]) => style ?? maybeOf(context)?.style ?? const VaultDropdownStyle();

  /// Wraps [child] so that a new route, such as a sheet or dialog, keeps the
  /// [strings] and [style] found at [context].
  static Widget carry(BuildContext context, {required Widget child}) {
    final theme = maybeOf(context);
    if (theme == null) return child;
    return VaultFillTheme(
      themeMode: theme.themeMode,
      palette: theme.palette,
      style: theme.style,
      strings: theme.strings,
      child: child,
    );
  }

  @override
  bool updateShouldNotify(VaultFillTheme oldWidget) =>
      oldWidget.themeMode != themeMode ||
      oldWidget.palette != palette ||
      oldWidget.style != style ||
      oldWidget.strings != strings;
}
