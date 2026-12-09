import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Talks to vault_fill's small Android and iOS plugin.
///
/// Every call works without the plugin, for example in tests or on other
/// platforms: it then does nothing, or falls back to Flutter's own APIs.
abstract final class VaultPlatform {
  static const MethodChannel _channel = MethodChannel('vault_fill');

  static int _secureRequests = 0;
  static final Set<VoidCallback> _captureListeners = {};
  static bool _handlerSet = false;

  /// Marks the window secure while at least one caller asks for it.
  static Future<void> requestSecure(bool on) async {
    final before = _secureRequests;
    _secureRequests = on ? before + 1 : (before - 1).clamp(0, 1 << 30);
    if ((before == 0) == (_secureRequests == 0)) return;
    await _invoke<void>('setSecure', _secureRequests > 0);
  }

  /// Whether the screen is being recorded or mirrored right now. Only iOS
  /// is asked; Android keeps passwords out with a secure window instead.
  static Future<bool> isCaptured() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return false;
    return await _invoke<bool>('isCaptured') ?? false;
  }

  /// Calls [listener] when screen recording starts or a screenshot is taken.
  static void addCaptureListener(VoidCallback listener) {
    _captureListeners.add(listener);
    if (_handlerSet) return;
    _handlerSet = true;
    _channel.setMethodCallHandler((call) async {
      final captured =
          call.method == 'screenshotTaken' ||
          (call.method == 'captureChanged' && call.arguments == true);
      if (!captured) return;
      for (final listener in [..._captureListeners]) {
        listener();
      }
    });
  }

  /// Stops calling [listener].
  static void removeCaptureListener(VoidCallback listener) =>
      _captureListeners.remove(listener);

  /// Copies [text]. On Android 13 and later, the copy is then marked as
  /// sensitive, so the system does not show it in its clipboard preview.
  static Future<void> copySensitive(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_invoke<bool>('copyText', {'text': text, 'sensitive': true}));
    }
  }

  /// Whether this install has run the vault named [namespace] before, or
  /// null when the plugin is not available.
  static Future<bool?> hasInstallMarker(String namespace) =>
      _invoke<bool>('hasInstallMarker', _markerName(namespace));

  /// Records that this install has run the vault named [namespace].
  static Future<void> setInstallMarker(String namespace) =>
      _invoke<void>('setInstallMarker', _markerName(namespace));

  static String _markerName(String namespace) =>
      sha256.convert(utf8.encode(namespace)).toString();

  static Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Forgets every request, for tests.
  @visibleForTesting
  static void resetForTest() {
    _secureRequests = 0;
    _captureListeners.clear();
    _handlerSet = false;
  }
}
