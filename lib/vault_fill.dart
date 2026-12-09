/// A Chrome-style saved-login dropdown for Flutter.
///
/// Start with [VaultFill], then wrap a login form in a [VaultFillGroup] and
/// each text field in a [VaultFillField].
library;

export 'src/controllers/vault_fill_controller.dart';
export 'src/models/vault_config.dart';
export 'src/models/vault_credential.dart';
export 'src/models/vault_strings.dart';
export 'src/models/vault_theme.dart';
export 'src/security/vault_authenticator.dart';
export 'src/storage/secure_vault_storage.dart';
export 'src/storage/vault_storage_adapter.dart';
export 'src/vault_fill_api.dart';
export 'src/widgets/vault_fill_field.dart';
export 'src/widgets/vault_fill_group.dart';
export 'src/widgets/vault_fill_theme.dart';
export 'src/widgets/vault_manager_sheet.dart';
