import 'package:local_auth/local_auth.dart';

/// The outcome of checking who the user is.
enum VaultAuthResult {
  /// The user was verified.
  success,

  /// The user canceled or failed the check.
  denied,

  /// The device cannot run the check. For example, no screen lock is set up.
  unavailable,
}

/// Checks that the person using the device may use a saved password.
///
/// Also implement [VaultAvailabilityCheck] so that vault_fill can tell
/// whether the check can run at all. Without it, vault_fill assumes it can.
abstract interface class VaultAuthenticator {
  /// Asks the user to verify themselves, showing [reason].
  Future<VaultAuthResult> authenticate(String reason);
}

/// Tells whether a [VaultAuthenticator] can run on this device.
///
/// When a check is needed before filling and this returns false,
/// `VaultFill.promptToSave` saves nothing and returns
/// `VaultSaveResult.authenticationUnavailable`, because the login could
/// never be filled in.
abstract interface class VaultAvailabilityCheck {
  /// Whether the check can run on this device.
  Future<bool> canAuthenticate();
}

/// A [VaultAuthenticator] that uses the `local_auth` plugin.
///
/// If a check is already on screen, later calls share its result instead of
/// opening a second system prompt.
class LocalVaultAuthenticator
    implements VaultAuthenticator, VaultAvailabilityCheck {
  /// Creates an authenticator.
  ///
  /// By default the user may enter the device PIN or passcode instead. Set
  /// [biometricOnly] to allow only a face or fingerprint.
  const LocalVaultAuthenticator({this.biometricOnly = false});

  /// Whether the device PIN or passcode is refused.
  final bool biometricOnly;

  static const String _fallbackReason = 'Verify it\'s you to use this password';

  static Future<VaultAuthResult>? _inFlight;

  @override
  Future<VaultAuthResult> authenticate(String reason) {
    final text = reason.trim().isEmpty ? _fallbackReason : reason;
    return _inFlight ??= _run(text).whenComplete(() => _inFlight = null);
  }

  Future<VaultAuthResult> _run(String reason) async {
    try {
      final passed = await LocalAuthentication().authenticate(
        localizedReason: reason,
        biometricOnly: biometricOnly,
        persistAcrossBackgrounding: true,
      );
      return passed ? VaultAuthResult.success : VaultAuthResult.denied;
    } on LocalAuthException catch (error) {
      return switch (error.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.authInProgress ||
        LocalAuthExceptionCode.userRequestedFallback => VaultAuthResult.denied,
        _ => VaultAuthResult.unavailable,
      };
    } on Object {
      return VaultAuthResult.unavailable;
    }
  }

  @override
  Future<bool> canAuthenticate() async {
    try {
      final auth = LocalAuthentication();
      if (!biometricOnly) return await auth.isDeviceSupported();
      return await auth.canCheckBiometrics &&
          (await auth.getAvailableBiometrics()).isNotEmpty;
    } on Object {
      return false;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is LocalVaultAuthenticator && other.biometricOnly == biometricOnly;

  @override
  int get hashCode => Object.hash(LocalVaultAuthenticator, biometricOnly);
}
