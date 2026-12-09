import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/vault_fill_controller.dart';
import '../models/vault_config.dart';
import '../models/vault_credential.dart';
import 'chrome_dropdown_overlay.dart';
import 'vault_fill_group.dart';
import 'vault_fill_theme.dart';

/// Which part of a login a field holds.
enum VaultFieldType {
  /// The email, username or ID. The dropdown filters as the user types.
  username,

  /// The password. The dropdown closes when the user types.
  password,
}

/// Adds the saved-login dropdown to a text field.
///
/// Wrap any `TextField` or `TextFormField`. The field keeps its own
/// decoration, validation, controller and focus node. A `VaultFillGroup` is
/// needed somewhere above this widget, and the field must use one of the
/// group's two controllers.
class VaultFillField extends StatefulWidget {
  /// Creates a wrapper around [child].
  const VaultFillField({
    super.key,
    required this.child,
    this.type,
    this.enabled = true,
  });

  /// The text field.
  final Widget child;

  /// Which part of a login this field holds.
  ///
  /// When null, it is worked out from the field's controller: the group's
  /// `passwordController` means [VaultFieldType.password], and anything else
  /// means [VaultFieldType.username].
  final VaultFieldType? type;

  /// Whether the dropdown may appear.
  final bool enabled;

  @override
  State<VaultFillField> createState() => _VaultFillFieldState();
}

class _VaultFillFieldState extends State<VaultFillField>
    with WidgetsBindingObserver {
  final OverlayPortalController _portal = OverlayPortalController();
  final LayerLink _link = LayerLink();

  VaultFillGroupState? _group;
  VaultFillController? _vault;
  TextEditingController? _text;
  ScrollPosition? _scrollPosition;
  String _lastText = '';

  bool _focused = false;
  bool _wantsOpen = false;
  bool _filtering = false;
  bool _visibleInScroll = true;
  bool _sheetOpen = false;
  bool _stayClosed = false;
  int _highlighted = -1;
  VaultFieldType _type = VaultFieldType.username;
  bool _typeCheckScheduled = false;

  VaultFieldType get _fieldType => widget.type ?? _type;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final group = VaultFillGroup.of(context);
    _group = group;
    if (_vault != group.vault) {
      _vault?.removeListener(_onVaultChanged);
      _vault = group.vault..addListener(_onVaultChanged);
    }
    _bindText();
    _scheduleTypeCheck();
    final position = Scrollable.maybeOf(context)?.position;
    if (_scrollPosition != position) {
      _scrollPosition?.removeListener(_checkVisibility);
      _scrollPosition = position?..addListener(_checkVisibility);
    }
    _scheduleSync();
  }

  @override
  void didUpdateWidget(VaultFillField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bindText();
    _scheduleTypeCheck();
    _scheduleSync();
  }

  void _scheduleTypeCheck() {
    if (_typeCheckScheduled) return;
    _typeCheckScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _typeCheckScheduled = false;
      if (mounted) _checkType();
    });
  }

  void _checkType() {
    final controller = _findTextController();
    if (controller == null) return;
    final config = _group!.widget;
    assert(
      identical(controller, config.usernameController) ||
          identical(controller, config.passwordController),
      'The text field inside this VaultFillField does not use either of the '
      "VaultFillGroup's controllers. Pass the group's usernameController or "
      'passwordController to the TextField or TextFormField.',
    );
    final type = identical(controller, config.passwordController)
        ? VaultFieldType.password
        : VaultFieldType.username;
    if (type == _type) return;
    _type = type;
    _bindText();
  }

  TextEditingController? _findTextController() {
    EditableText? found;
    void visit(Element element) {
      if (found != null) return;
      final widget = element.widget;
      if (widget is EditableText) {
        found = widget;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found?.controller;
  }

  void _bindText() {
    final config = _group!.widget;
    final text = _fieldType == VaultFieldType.username
        ? config.usernameController
        : config.passwordController;
    if (_text == text) return;
    _text?.removeListener(_onTextChanged);
    _text = text..addListener(_onTextChanged);
    _lastText = text.text;
  }

  @override
  void didChangeMetrics() {
    if (_portal.isShowing) setState(() {});
    _checkVisibility();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vault?.removeListener(_onVaultChanged);
    _text?.removeListener(_onTextChanged);
    _scrollPosition?.removeListener(_checkVisibility);
    super.dispose();
  }

  List<VaultCredential> get _matches {
    final group = _group!;
    final vault = group.vault;
    if (vault.isDisposed || !vault.isLoaded) return const [];
    final query = _filtering && _fieldType == VaultFieldType.username
        ? group.widget.usernameController.text
        : '';
    return vault.search(group.widget.domain, query);
  }

  bool get _usesSheet => switch (_group!.widget.displayMode) {
    VaultDisplayMode.overlay => false,
    VaultDisplayMode.bottomSheet => true,
    VaultDisplayMode.adaptive =>
      MediaQuery.sizeOf(context).width < _group!.widget.compactBreakpoint,
  };

  void _onVaultChanged() {
    if (_wantsOpen) _scheduleSync(openSheet: true);
  }

  void _onTextChanged() {
    final text = _text!.text;
    if (text == _lastText) return;
    _lastText = text;
    if (!_focused || _group!.isFilling) return;
    if (_fieldType == VaultFieldType.password) {
      _stayClosed = true;
      _close();
      return;
    }
    _filtering = true;
    _highlighted = -1;
    _stayClosed = false;
    _wantsOpen = true;
    _scheduleSync();
  }

  void _onFocusChanged(bool focused) {
    _focused = focused;
    if (focused) {
      if (_stayClosed || _sheetOpen) return;
      _open();
    } else {
      if (!_sheetOpen && !_group!.isFilling) _stayClosed = false;
      _close();
    }
  }

  void _onTapInside() {
    _stayClosed = false;
    if (_focused && !_portal.isShowing) _open();
  }

  void _open() {
    _filtering = false;
    _highlighted = -1;
    _wantsOpen = true;
    _checkVisibility();
    _scheduleSync(openSheet: true);
  }

  void _close() {
    _wantsOpen = false;
    _highlighted = -1;
    _scheduleSync();
  }

  bool _syncScheduled = false;
  bool _sheetRequested = false;

  void _scheduleSync({bool openSheet = false}) {
    _sheetRequested |= openSheet;
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      _sync();
    } else if (!_syncScheduled) {
      _syncScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _syncScheduled = false;
        _sync();
      });
    }
  }

  void _sync() {
    if (!mounted) return;
    final openSheet = _sheetRequested;
    _sheetRequested = false;
    final canOpen = _wantsOpen && widget.enabled && _matches.isNotEmpty;

    if (canOpen && _visibleInScroll && !_usesSheet) {
      _portal.show();
      setState(() {});
    } else if (_portal.isShowing) {
      _portal.hide();
    }
    if (canOpen && openSheet && _usesSheet && !_sheetOpen) {
      unawaited(_showSheet());
    }
  }

  void _checkVisibility() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final visible = _isVisibleInScroll();
      if (visible == _visibleInScroll) return;
      _visibleInScroll = visible;
      _sync();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  bool _isVisibleInScroll() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is! RenderBox) return true;
    final view = viewport as RenderBox;
    final field = box.localToGlobal(Offset.zero) & box.size;
    final area = view.localToGlobal(Offset.zero) & view.size;
    return field.bottom > area.top && field.top < area.bottom;
  }

  void _select(VaultCredential credential) {
    _stayClosed = true;
    _close();
    unawaited(_group!.fill(credential));
  }

  void _manage() {
    _stayClosed = true;
    _close();
    _group!.openManager();
  }

  Future<void> _showSheet() async {
    _sheetOpen = true;
    final group = _group!;
    final palette = group.resolvePalette(context);
    final style = group.resolveStyle(context);
    final strings = VaultFillTheme.stringsOf(context);
    final credentials = _matches;
    final choice = await showModalBottomSheet<Object>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      clipBehavior: Clip.antiAlias,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              strings.useSavedPassword,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: palette.onSurface,
              ),
            ),
          ),
          Flexible(
            child: SafeArea(
              top: false,
              child: ChromeDropdownCard(
                credentials: credentials,
                palette: palette,
                style: style,
                strings: strings,
                flat: true,
                onSelected: (item) => Navigator.pop(context, item),
                onManage: () => Navigator.pop(context, true),
              ),
            ),
          ),
        ],
      ),
    );
    _sheetOpen = false;
    if (!mounted) return;
    _stayClosed = true;
    _close();
    if (choice is VaultCredential) {
      await group.fill(choice);
    } else if (choice == true) {
      group.openManager();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || !_portal.isShowing) {
      return KeyEventResult.ignored;
    }
    final items = _matches;
    if (items.isEmpty) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _stayClosed = true;
      _close();
    } else if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _highlighted = (_highlighted + 1) % items.length);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _highlighted =
            (_highlighted <= 0 ? items.length : _highlighted) - 1,
      );
    } else if (key == LogicalKeyboardKey.enter &&
        _highlighted >= 0 &&
        _highlighted < items.length) {
      _select(items[_highlighted]);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final group = VaultFillGroup.of(context);
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (context, info) => ChromeDropdownOverlay(
        link: _link,
        info: info,
        tapGroup: this,
        credentials: _matches,
        palette: group.resolvePalette(context),
        style: group.resolveStyle(context),
        strings: VaultFillTheme.stringsOf(context),
        highlightedIndex: _highlighted,
        onSelected: _select,
        onManage: _manage,
      ),
      child: CompositedTransformTarget(
        link: _link,
        child: TapRegion(
          groupId: this,
          onTapInside: (_) => _onTapInside(),
          onTapOutside: (_) => _close(),
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            includeSemantics: false,
            onFocusChange: _onFocusChanged,
            onKeyEvent: _onKey,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
