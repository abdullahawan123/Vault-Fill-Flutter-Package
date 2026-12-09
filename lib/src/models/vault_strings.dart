import 'package:flutter/foundation.dart';

/// Every piece of text vault_fill shows, so that you can translate it.
///
/// The defaults are English. Pass your own to a `VaultFillTheme`:
///
/// ```dart
/// VaultFillTheme(
///   strings: VaultFillStrings(
///     savePasswordTitle: 'Passwort speichern?',
///     copied: (username) => '$username kopiert',
///   ),
///   child: MyLoginPage(),
/// )
/// ```
@immutable
class VaultFillStrings {
  /// Creates the strings. Any you leave out stay in English.
  const VaultFillStrings({
    this.savePasswordTitle = 'Save password?',
    this.updatePasswordTitle = 'Update password?',
    this.save = 'Save',
    this.update = 'Update',
    this.never = 'Never',
    this.close = 'Close',
    this.useSavedPassword = 'Use a saved password?',
    this.managePasswords = 'Manage passwords...',
    this.savedPasswords = 'Saved passwords',
    this.noSavedPasswords = 'No saved passwords yet',
    this.loading = 'Loading...',
    this.neverSaved = 'Never saved',
    this.deleteConfirmation = 'Delete this password?',
    this.delete = 'Delete',
    this.cancel = 'Cancel',
    this.showPassword = 'Show password',
    this.hidePassword = 'Hide password',
    this.passwordHidden = 'Password hidden',
    this.authenticationUnavailable =
        'Screen lock or biometrics are not set up on this device.',
    this.passwordNotShown = 'The password could not be shown.',
    this.somethingWentWrong = 'Something went wrong. Please try again.',
    this.authenticationReason = 'Verify it\'s you to use this password',
    this.copied = _copied,
    this.deleted = _deleted,
    this.copyUsername = _copyUsername,
    this.deleteLogin = _deleteLogin,
    this.allowSaving = _allowSaving,
    this.fillLogin = _fillLogin,
  });

  /// The title of the save prompt for a new login.
  final String savePasswordTitle;

  /// The title of the save prompt when a saved password would change.
  final String updatePasswordTitle;

  /// The save button.
  final String save;

  /// The update button.
  final String update;

  /// The button that stops save prompts for a site.
  final String never;

  /// The label of close buttons.
  final String close;

  /// The title of the bottom sheet that lists saved logins.
  final String useSavedPassword;

  /// The last row of the list, which opens the password manager.
  final String managePasswords;

  /// The title of the password manager.
  final String savedPasswords;

  /// Shown in the password manager when nothing is saved.
  final String noSavedPasswords;

  /// Shown in the password manager while logins load.
  final String loading;

  /// The heading above sites for which the user chose "Never".
  final String neverSaved;

  /// The question before a login is deleted.
  final String deleteConfirmation;

  /// The delete button.
  final String delete;

  /// The cancel button.
  final String cancel;

  /// The tooltip that shows a password.
  final String showPassword;

  /// The tooltip that hides a password.
  final String hidePassword;

  /// What a screen reader says instead of reading the dots of a hidden
  /// password.
  final String passwordHidden;

  /// Shown when the device has no screen lock or biometrics.
  final String authenticationUnavailable;

  /// Shown when a password could not be shown.
  final String passwordNotShown;

  /// Shown when storage fails.
  final String somethingWentWrong;

  /// The message in the system check prompt, unless
  /// `VaultSecurityConfig.authenticationReason` is set.
  final String authenticationReason;

  /// Shown after a username is copied.
  final String Function(String username) copied;

  /// Shown after a login is deleted.
  final String Function(String username) deleted;

  /// The tooltip of the copy button.
  final String Function(String username) copyUsername;

  /// The tooltip of the delete button.
  final String Function(String username) deleteLogin;

  /// The tooltip that undoes a "Never" choice for [domain].
  final String Function(String domain) allowSaving;

  /// What a screen reader says for a row in the list of saved logins.
  final String Function(String username, String domain) fillLogin;

  static String _copied(String username) => 'Copied $username';
  static String _deleted(String username) => 'Deleted $username';
  static String _copyUsername(String username) => 'Copy $username';
  static String _deleteLogin(String username) => 'Delete $username';
  static String _allowSaving(String domain) => 'Allow saving for $domain';
  static String _fillLogin(String username, String domain) =>
      'Fill in $username for $domain';
}
