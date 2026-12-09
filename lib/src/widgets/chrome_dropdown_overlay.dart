import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/vault_credential.dart';
import '../models/vault_strings.dart';
import '../models/vault_theme.dart';

const double _caretHeight = 8;
const double _footerHeight = 48;
const double _screenMargin = 8;

double _scaled(BuildContext context, double height) =>
    height * math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

/// Places a [ChromeDropdownCard] below the text field, or above it when there
/// is not enough room below.
class ChromeDropdownOverlay extends StatelessWidget {
  /// Creates the overlay.
  const ChromeDropdownOverlay({
    super.key,
    required this.link,
    required this.info,
    required this.tapGroup,
    required this.credentials,
    required this.palette,
    required this.style,
    required this.highlightedIndex,
    required this.onSelected,
    required this.onManage,
    this.strings = const VaultFillStrings(),
  });

  /// The text.
  final VaultFillStrings strings;

  /// Ties the card to the text field.
  final LayerLink link;

  /// The field's current size and place.
  final OverlayChildLayoutInfo info;

  /// Taps in this group do not count as "outside" the field.
  final Object tapGroup;

  /// The logins to show.
  final List<VaultCredential> credentials;

  /// The colors.
  final VaultPalette palette;

  /// The look of the card.
  final VaultDropdownStyle style;

  /// The row picked with the arrow keys, or -1.
  final int highlightedIndex;

  /// Called when a login is chosen.
  final ValueChanged<VaultCredential> onSelected;

  /// Called when "Manage passwords..." is tapped.
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final field = MatrixUtils.transformRect(
      info.childPaintTransform,
      Offset.zero & info.childSize,
    );
    final screen = info.overlaySize;
    final media = MediaQueryData.fromView(View.of(context));
    final top = media.viewPadding.top + _screenMargin;
    final bottom =
        screen.height -
        math.max(media.viewInsets.bottom, media.viewPadding.bottom) -
        _screenMargin;

    final spaceBelow = bottom - field.bottom - style.gap;
    final spaceAbove = field.top - style.gap - top;
    final rows = math.min(credentials.length, style.maxVisibleItems);
    final wantedHeight =
        _scaled(context, style.itemHeight) * rows +
        (style.showManageFooter ? _scaled(context, _footerHeight) + 1 : 0) +
        (style.showCaret ? _caretHeight : 0);
    final above = spaceBelow < wantedHeight && spaceAbove > spaceBelow;
    final height = math.min(wantedHeight, above ? spaceAbove : spaceBelow);
    final offScreen = field.bottom < top || field.top > bottom;
    if (offScreen || height < 48) return const SizedBox.shrink();

    final customWidth = style.width;
    var width = info.childSize.width;
    var dx = 0.0;
    if (customWidth != null) {
      final maxWidth = math.max(0.0, screen.width - 2 * _screenMargin);
      width = math.min(customWidth, maxWidth);
      final isRtl = Directionality.of(context) == TextDirection.rtl;
      final wantedLeft = isRtl ? field.right - width : field.left;
      final maxLeft = math.max(
        _screenMargin,
        screen.width - width - _screenMargin,
      );
      dx = wantedLeft.clamp(_screenMargin, maxLeft) - field.left;
    }

    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          width: width,
          height: height,
          child: CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            targetAnchor: above ? Alignment.topLeft : Alignment.bottomLeft,
            followerAnchor: above ? Alignment.bottomLeft : Alignment.topLeft,
            offset: Offset(dx, above ? -style.gap : style.gap),
            child: TapRegion(
              groupId: tapGroup,
              child: TextFieldTapRegion(
                child: ExcludeFocus(
                  child: _OpenAnimation(
                    duration: style.openDuration,
                    above: above,
                    child: ChromeDropdownCard(
                      credentials: credentials,
                      palette: palette,
                      style: style,
                      strings: strings,
                      highlightedIndex: highlightedIndex,
                      onSelected: onSelected,
                      onManage: onManage,
                      caretBelow: above,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Grows the card out of its arrow when it opens.
class _OpenAnimation extends StatelessWidget {
  const _OpenAnimation({
    required this.duration,
    required this.above,
    required this.child,
  });

  final Duration duration;
  final bool above;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : duration,
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.scale(
        scale: 0.92 + 0.08 * value,
        alignment: above
            ? AlignmentDirectional.bottomStart.resolve(
                Directionality.of(context),
              )
            : AlignmentDirectional.topStart.resolve(Directionality.of(context)),
        child: child,
      ),
    ),
  );
}

/// The card that lists saved logins.
class ChromeDropdownCard extends StatefulWidget {
  /// Creates the card.
  const ChromeDropdownCard({
    super.key,
    required this.credentials,
    required this.palette,
    required this.style,
    required this.onSelected,
    required this.onManage,
    this.highlightedIndex = -1,
    this.caretBelow = false,
    this.flat = false,
    this.strings = const VaultFillStrings(),
  });

  /// The text.
  final VaultFillStrings strings;

  /// The logins to show.
  final List<VaultCredential> credentials;

  /// The colors.
  final VaultPalette palette;

  /// The look of the card.
  final VaultDropdownStyle style;

  /// Called when a login is chosen.
  final ValueChanged<VaultCredential> onSelected;

  /// Called when "Manage passwords..." is tapped.
  final VoidCallback onManage;

  /// The row picked with the arrow keys, or -1.
  final int highlightedIndex;

  /// Whether the arrow is at the bottom of the card.
  final bool caretBelow;

  /// Whether to leave out the arrow, border and shadow, as in a bottom sheet.
  final bool flat;

  @override
  State<ChromeDropdownCard> createState() => _ChromeDropdownCardState();
}

class _ChromeDropdownCardState extends State<ChromeDropdownCard> {
  final ScrollController _scroll = ScrollController();

  @override
  void didUpdateWidget(ChromeDropdownCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.highlightedIndex;
    if (index >= 0 && index != oldWidget.highlightedIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showRow(index));
    }
  }

  void _showRow(int index) {
    if (!mounted || !_scroll.hasClients) return;
    final height = _scaled(context, widget.style.itemHeight);
    final position = _scroll.position;
    final rowTop = index * height;
    if (rowTop < position.pixels) {
      _scroll.jumpTo(rowTop);
    } else if (rowTop + height > position.pixels + position.viewportDimension) {
      _scroll.jumpTo(
        math.min(
          rowTop + height - position.viewportDimension,
          position.maxScrollExtent,
        ),
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final palette = widget.palette;
    final caret = style.showCaret && !widget.flat;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Theme(
      data: palette.toThemeData(),
      child: Material(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: widget.flat ? 0 : style.elevation,
        clipBehavior: Clip.antiAlias,
        shape: widget.flat
            ? null
            : _CardShape(
                radius: style.borderRadius,
                caretHeight: caret ? _caretHeight : 0,
                caretBelow: widget.caretBelow,
                caretAtRight: isRtl,
                side: BorderSide(color: palette.divider),
              ),
        child: Padding(
          padding: EdgeInsets.only(
            top: caret && !widget.caretBelow ? _caretHeight : 0,
            bottom: caret && widget.caretBelow ? _caretHeight : 0,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ListView.builder(
                  controller: _scroll,
                  padding: EdgeInsets.zero,
                  primary: false,
                  shrinkWrap: true,
                  itemExtent: _scaled(context, style.itemHeight),
                  itemCount: widget.credentials.length,
                  itemBuilder: _buildRow,
                ),
              ),
              if (style.showManageFooter) ...[
                Divider(height: 1, thickness: 1, color: palette.divider),
                _buildFooter(context),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, int index) {
    final credential = widget.credentials[index];
    final highlighted = index == widget.highlightedIndex;
    void select() => widget.onSelected(credential);
    return widget.style.itemBuilder?.call(
          context,
          credential,
          highlighted,
          select,
        ) ??
        _CredentialRow(
          key: ValueKey('vault-item-${credential.id}'),
          credential: credential,
          palette: widget.palette,
          style: widget.style,
          strings: widget.strings,
          highlighted: highlighted,
          onTap: select,
        );
  }

  Widget _buildFooter(BuildContext context) => SizedBox(
    height: _scaled(context, _footerHeight),
    child: InkWell(
      onTap: widget.onManage,
      canRequestFocus: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(Icons.key_outlined, size: 20, color: widget.palette.muted),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                widget.style.manageLabel ?? widget.strings.managePasswords,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: widget.palette.onSurface),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CredentialRow extends StatelessWidget {
  const _CredentialRow({
    super.key,
    required this.credential,
    required this.palette,
    required this.style,
    required this.strings,
    required this.highlighted,
    required this.onTap,
  });

  final VaultCredential credential;
  final VaultPalette palette;
  final VaultDropdownStyle style;
  final VaultFillStrings strings;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final small = TextStyle(fontSize: 12, height: 1.3, color: palette.muted);
    return Semantics(
      button: true,
      label: strings.fillLogin(credential.username, credential.domain),
      excludeSemantics: true,
      onTap: onTap,
      child: Ink(
        color: highlighted ? palette.highlight : null,
        child: InkWell(
          onTap: onTap,
          canRequestFocus: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                VaultGlobeIcon(palette: palette),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        credential.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.bold,
                          color: palette.onSurface,
                        ).merge(style.usernameStyle),
                      ),
                      Text(
                        credential.domain,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small.merge(style.domainStyle),
                      ),
                      Text(
                        kVaultPasswordMask,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: small.merge(style.passwordStyle),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The round globe icon next to a login.
class VaultGlobeIcon extends StatelessWidget {
  /// Creates the icon.
  const VaultGlobeIcon({super.key, required this.palette});

  /// The colors.
  final VaultPalette palette;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: palette.iconBackground,
      shape: BoxShape.circle,
    ),
    child: Icon(Icons.public, size: 20, color: palette.muted),
  );
}

/// A rounded rectangle with a small arrow on its top or bottom edge.
class _CardShape extends ShapeBorder {
  const _CardShape({
    required this.radius,
    required this.caretHeight,
    required this.caretBelow,
    required this.caretAtRight,
    required this.side,
  });

  final double radius;
  final double caretHeight;
  final bool caretBelow;
  final bool caretAtRight;
  final BorderSide side;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final body = Rect.fromLTRB(
      rect.left,
      rect.top + (caretBelow ? 0 : caretHeight),
      rect.right,
      rect.bottom - (caretBelow ? caretHeight : 0),
    );
    final card = Path()
      ..addRRect(RRect.fromRectAndRadius(body, Radius.circular(radius)));
    if (caretHeight == 0) return card;

    final inset = math.min(radius + 18, rect.width / 2);
    final x = caretAtRight ? rect.right - inset : rect.left + inset;
    final base = caretBelow ? body.bottom : body.top;
    final tip = caretBelow ? rect.bottom : rect.top;
    final arrow = Path()
      ..moveTo(x - caretHeight, base)
      ..lineTo(x, tip)
      ..lineTo(x + caretHeight, base)
      ..close();
    return Path.combine(PathOperation.union, card, arrow);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      canvas.drawPath(getOuterPath(rect), side.toPaint());

  @override
  ShapeBorder scale(double t) => _CardShape(
    radius: radius * t,
    caretHeight: caretHeight * t,
    caretBelow: caretBelow,
    caretAtRight: caretAtRight,
    side: side.scale(t),
  );

  @override
  bool operator ==(Object other) =>
      other is _CardShape &&
      other.radius == radius &&
      other.caretHeight == caretHeight &&
      other.caretBelow == caretBelow &&
      other.caretAtRight == caretAtRight &&
      other.side == side;

  @override
  int get hashCode =>
      Object.hash(radius, caretHeight, caretBelow, caretAtRight, side);
}
