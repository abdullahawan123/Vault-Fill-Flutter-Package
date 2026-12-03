import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// The outcome of checking who the user is.
enum VaultAuthResult {
  /// The user was verified.
  success,

  /// The user canceled or failed the check.
  denied,

  /// The device cannot run the check. For example, no fingerprint is set up.
  unavailable,
}

/// Checks that the person using the device is its owner.
abstract interface class VaultAuthenticator {
  /// Asks the user to verify themselves, showing [reason].
  Future<VaultAuthResult> authenticate(String reason);
}

/// A [VaultAuthenticator] that uses the `local_auth` plugin.
class LocalVaultAuthenticator implements VaultAuthenticator {
  /// Creates an authenticator.
  ///
  /// By default the user may enter the device PIN or passcode instead. Set
  /// [biometricOnly] to allow only a face or fingerprint.
  const LocalVaultAuthenticator({this.biometricOnly = false});

  /// Whether the device PIN or passcode is refused.
  final bool biometricOnly;

  @override
  Future<VaultAuthResult> authenticate(String reason) async {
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
    } on MissingPluginException {
      return VaultAuthResult.unavailable;
    } on PlatformException {
      return VaultAuthResult.unavailable;
    } on UnimplementedError {
      return VaultAuthResult.unavailable;
    }
  }
}
