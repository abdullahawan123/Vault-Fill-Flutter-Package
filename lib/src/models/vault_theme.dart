import 'package:material_ui/material_ui.dart';

import 'vault_credential.dart';

/// Which color theme to use.
enum VaultThemeMode {
  /// Follows your app's light or dark theme, from `Theme.of(context)`.
  /// This is the default.
  app,

  /// Chrome's dark colors.
  dark,

  /// Chrome's light colors.
  light,

  /// Follows the phone's light or dark setting, even when your app's theme
  /// differs.
  system,
}

/// Builds a custom dropdown row. Call [onSelected] when the row is chosen.
///
/// The [credential] given to this builder has an empty password.
typedef VaultItemBuilder = Widget Function(
  BuildContext context,
  VaultCredential credential,
  bool highlighted,
  VoidCallback onSelected,
);

/// The colors used by every vault_fill widget.
@immutable
class VaultPalette {
  /// Creates a palette.
  const VaultPalette({
    required this.brightness,
    required this.surface,
    required this.onSurface,
    required this.muted,
    required this.divider,
    required this.highlight,
    required this.iconBackground,
    required this.accent,
    required this.onAccent,
  });

  /// Chrome's dark colors.
  static const VaultPalette dark = VaultPalette(
    brightness: Brightness.dark,
    surface: Color(0xFF202124),
    onSurface: Color(0xFFE8EAED),
    muted: Color(0xFF9AA0A6),
    divider: Color(0xFF3C4043),
    highlight: Color(0xFF35363A),
    iconBackground: Color(0xFF3C4043),
    accent: Color(0xFF8AB4F8),
    onAccent: Color(0xFF202124),
  );

  /// Chrome's light colors.
  static const VaultPalette light = VaultPalette(
    brightness: Brightness.light,
    surface: Color(0xFFFFFFFF),
    onSurface: Color(0xFF202124),
    muted: Color(0xFF5F6368),
    divider: Color(0xFFDADCE0),
    highlight: Color(0xFFF1F3F4),
    iconBackground: Color(0xFFE8EAED),
    accent: Color(0xFF1A73E8),
    onAccent: Color(0xFFFFFFFF),
  );

  /// Builds a palette from your app's colors.
  ///
  /// The card uses `surfaceContainerHigh`, text uses `onSurface` and
  /// `onSurfaceVariant`, lines use `outlineVariant`, and buttons use
  /// `primary`.
  factory VaultPalette.fromColorScheme(ColorScheme scheme) => VaultPalette(
    brightness: scheme.brightness,
    surface: scheme.surfaceContainerHigh,
    onSurface: scheme.onSurface,
    muted: scheme.onSurfaceVariant,
    divider: scheme.outlineVariant,
    highlight: scheme.surfaceContainerHighest,
    iconBackground: scheme.surfaceContainerHighest,
    accent: scheme.primary,
    onAccent: scheme.onPrimary,
  );

  /// Picks the palette for [mode].
  ///
  /// [VaultThemeMode.app] reads `Theme.of(context)`, so the palette changes
  /// when your app's theme does.
  static VaultPalette resolve(BuildContext context, VaultThemeMode mode) {
    final brightness = switch (mode) {
      VaultThemeMode.app => Theme.of(context).brightness,
      VaultThemeMode.dark => Brightness.dark,
      VaultThemeMode.light => Brightness.light,
      VaultThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    return brightness == Brightness.dark ? dark : light;
  }

  /// Whether this is a light or a dark palette.
  final Brightness brightness;

  /// The background color.
  final Color surface;

  /// The main text color.
  final Color onSurface;

  /// The color of less important text and icons.
  final Color muted;

  /// The color of borders and dividing lines.
  final Color divider;

  /// The background of the row picked with the arrow keys.
  final Color highlight;

  /// The background of the round globe icon.
  final Color iconBackground;

  /// The color of buttons.
  final Color accent;

  /// The color of text on top of [accent].
  final Color onAccent;

  @override
  bool operator ==(Object other) =>
      other is VaultPalette &&
      other.brightness == brightness &&
      other.surface == surface &&
      other.onSurface == onSurface &&
      other.muted == muted &&
      other.divider == divider &&
      other.highlight == highlight &&
      other.iconBackground == iconBackground &&
      other.accent == accent &&
      other.onAccent == onAccent;

  @override
  int get hashCode => Object.hash(
    brightness,
    surface,
    onSurface,
    muted,
    divider,
    highlight,
    iconBackground,
    accent,
    onAccent,
  );

  /// Returns a Material theme that matches this palette.
  ThemeData toThemeData() => ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      surface: surface,
      onSurface: onSurface,
    ),
  );
}

/// Adjusts the look of the dropdown.
@immutable
class VaultDropdownStyle {
  /// Creates a style. Every setting has a Chrome-like default.
  const VaultDropdownStyle({
    this.palette,
    this.borderRadius = 12,
    this.elevation = 8,
    this.maxVisibleItems = 4,
    this.itemHeight = 72,
    this.width,
    this.gap = 4,
    this.showCaret = true,
    this.showManageFooter = true,
    @Deprecated('Use VaultFillStrings.managePasswords instead.')
    this.manageLabel,
    this.usernameStyle,
    this.domainStyle,
    this.passwordStyle,
    this.itemBuilder,
    this.openDuration = const Duration(milliseconds: 180),
  }) : assert(borderRadius >= 0),
       assert(elevation >= 0),
       assert(maxVisibleItems > 0),
       assert(itemHeight > 0);

  /// Custom colors. When null, the theme mode decides.
  ///
  /// [VaultPalette.fromColorScheme] matches your app's colors.
  final VaultPalette? palette;

  /// How round the card's corners are.
  final double borderRadius;

  /// How strong the card's shadow is.
  final double elevation;

  /// How many rows are visible before the list scrolls.
  final int maxVisibleItems;

  /// The height of one row. It grows with the user's text size.
  final double itemHeight;

  /// The card's width. When null, it matches the text field.
  final double? width;

  /// The space between the text field and the card.
  final double gap;

  /// Whether to draw the small arrow pointing at the text field.
  final bool showCaret;

  /// Whether to show the "Manage passwords..." row.
  final bool showManageFooter;

  /// The text of the "Manage passwords..." row. When null,
  /// `VaultFillStrings.managePasswords` is used.
  @Deprecated('Use VaultFillStrings.managePasswords instead.')
  final String? manageLabel;

  /// Changes to the username's text style.
  final TextStyle? usernameStyle;

  /// Changes to the domain's text style.
  final TextStyle? domainStyle;

  /// Changes to the masked password's text style.
  final TextStyle? passwordStyle;

  /// How long the opening animation takes.
  ///
  /// The animation is skipped when the user has turned animations off.
  final Duration openDuration;

  /// Replaces the default row.
  final VaultItemBuilder? itemBuilder;

  @override
  bool operator ==(Object other) =>
      other is VaultDropdownStyle &&
      other.palette == palette &&
      other.borderRadius == borderRadius &&
      other.elevation == elevation &&
      other.maxVisibleItems == maxVisibleItems &&
      other.itemHeight == itemHeight &&
      other.width == width &&
      other.gap == gap &&
      other.showCaret == showCaret &&
      other.showManageFooter == showManageFooter &&
      other.manageLabel == manageLabel &&
      other.usernameStyle == usernameStyle &&
      other.domainStyle == domainStyle &&
      other.passwordStyle == passwordStyle &&
      other.itemBuilder == itemBuilder &&
      other.openDuration == openDuration;

  @override
  int get hashCode => Object.hash(
    palette,
    borderRadius,
    elevation,
    maxVisibleItems,
    itemHeight,
    width,
    gap,
    showCaret,
    showManageFooter,
    manageLabel,
    usernameStyle,
    domainStyle,
    passwordStyle,
    itemBuilder,
    openDuration,
  );
}
