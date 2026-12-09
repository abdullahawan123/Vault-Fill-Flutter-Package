/// Helpers for testing apps that use vault_fill.
///
/// ```dart
/// final vault = VaultFillController(
///   security: VaultSecurityConfig.biometricProtected(
///     authenticator: FakeVaultAuthenticator(VaultAuthResult.success),
///   ),
///   storage: InMemoryVaultStorage(),
/// );
/// ```
library;

import 'src/security/vault_authenticator.dart';

export 'src/storage/vault_storage_adapter.dart' show InMemoryVaultStorage;

/// A [VaultAuthenticator] that answers with a fixed [result], without any
/// system prompt.
class FakeVaultAuthenticator
    implements VaultAuthenticator, VaultAvailabilityCheck {
  /// Creates an authenticator that always answers [result].
  ///
  /// [canAuthenticate] is what [VaultAvailabilityCheck.canAuthenticate]
  /// returns.
  FakeVaultAuthenticator(this.result, {this._canAuthenticate = true});

  /// The answer to every check. You can change it during a test.
  VaultAuthResult result;

  bool _canAuthenticate;

  /// The messages of every check so far.
  final List<String> reasons = [];

  /// How many checks have run.
  int get calls => reasons.length;

  /// Changes what [canAuthenticate] returns.
  set available(bool value) => _canAuthenticate = value;

  @override
  Future<VaultAuthResult> authenticate(String reason) async {
    reasons.add(reason);
    return result;
  }

  @override
  Future<bool> canAuthenticate() async => _canAuthenticate;
}
