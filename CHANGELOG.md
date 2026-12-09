## 0.3.0

### Breaking

- `VaultFill.controller` throws a `StateError` in debug mode when read before
  `VaultFill.initialize`. Call `await VaultFill.initialize()` before `runApp`,
  or pass a `controller`.
- The default `themeMode` is now `VaultThemeMode.app`, which follows your
  app's theme. Pass `VaultThemeMode.dark` to keep the old look.
- `VaultThemeMode` gained `app` and `VaultSaveResult` gained
  `authenticationUnavailable`. Add them to exhaustive `switch`es.
- `onAutofillComplete`, `VaultFill.save` and `VaultFillController.save` give
  the login without its password. Read the password from your controller.
- `VaultCredential.toJson` leaves the password out. Use `toJsonWithPassword`
  where you really need it.
- `VaultCredential ==` and `hashCode` compare the `id` only. Use
  `contentEquals` to compare every field.
- `VaultSavePrompt.silent` respects "Never". Pass `ignoreNever: true` for the
  old behavior.
- `VaultSecurityConfig.authenticationReason` is a `String?`. Null or blank
  uses `VaultFillStrings.authenticationReason`.
- `VaultManagerSheet`'s `palette` is nullable and defaults to your app's
  theme. Pass `palette: VaultPalette.dark` for the old look.
- `VaultFillGroup.style` and the `themeMode` parameters of `VaultFillGroup`,
  `promptToSave` and `showManager` are nullable; null means "use the
  `VaultFillTheme`, or the default".
- `VaultFillController` methods throw a `StateError` after `dispose`. Stop
  using a controller once it is disposed.
- `normalizeDomain` also removes user info, paths without a scheme, trailing
  dots and default ports, and decodes international names. Stored logins
  are moved to the new form automatically.

### Added

- In debug mode, `VaultFillGroup` fails an assert when the app is built with `package:flutter/material.dart` in place of `package:material_ui`, instead of the manager failing later.
- `VaultFillTheme`, to set palette, list style and text once.
- `VaultFillStrings`: every user-visible string can be translated.
- `VaultPalette.fromColorScheme` to match your app's colors.
- `VaultThemeMode.app`.
- `VaultFill.initialize(onCorrupted:)` with `VaultOnCorrupted`,
  `VaultFill.resetCorruptedVault` and `VaultFillController.resetCorrupted`.
- `VaultFill.initialize(clearOnReinstall:)`.
- `VaultFill.isInitialized`.
- `VaultSecurityConfig.encrypted(authenticateOnFill:)`.
- `VaultSecurityConfig.protectRevealedPasswords`.
- `VaultFill.promptToSave(ignoreNever:)`.
- `VaultFillController.canFill`, `isDisposed`, and a `reason` on `unlock`
  and `reveal`.
- `VaultAvailabilityCheck`, which `LocalVaultAuthenticator` implements.
- `VaultFineGrainedStorage`, for adapters that can read one login at a time.
  Existing adapters keep working without it.
- `VaultStorageException.isCorrupted`.
- `VaultCredential.idFor`, `contentEquals`, `toJsonWithPassword`, and
  `copyWith(clearDisplayName:)`.
- `VaultFillField.type` is optional; it is worked out from the controller.
- `package:vault_fill/testing.dart` with `FakeVaultAuthenticator` and
  `InMemoryVaultStorage`.
- A small Android and iOS plugin for screen protection, sensitive copies and
  the reinstall marker.

### Fixed

- One damaged storage value no longer locks the user out: a damaged login
  is removed alone, and a damaged index can be reset.
- Controllers on the same namespace or adapter now see each other's changes.
- `clear(keepNeverChoices: true)` runs in one storage step.
- `promptToSave` checks its input before showing anything.
- Re-running `initialize` with the same settings no longer replaces the
  vault, and widgets follow a replaced vault.
- `fill` gives up if the shared vault changes during the check.
- An authenticator that throws counts as `unavailable`.
- `LocalVaultAuthenticator` shares one system prompt between overlapping
  calls.
- Times keep their exact moment through JSON.

### Security

- Listing logins no longer decrypts any password, and filling decrypts only
  the chosen one. Each password has its own key, named by a SHA-256 hash.
- Stored data carries a schema version; 0.2 data is moved once.
- Shown passwords in the manager are hidden when the app becomes inactive,
  after a screenshot, and while the screen is recorded. Android blocks
  screenshots while one is shown.
- Copied usernames are marked sensitive on Android 13+ and stay on the
  device on iOS. Passwords are never copied.
- Screen readers say "Password hidden" instead of reading the dots.
- `promptToSave` saves nothing when a needed check can't run on the device.
- The check message is never empty.

## 0.2.0

- Added `VaultFill.forget` to delete one person's login, for example when they
  sign out of a shared device.
- Added `VaultFill.clear`. It can keep the user's "Never" choices.
- README: added sections on several accounts, changed passwords, shared
  devices, and the phone's own password manager.

## 0.1.1

- Added pictures with matching code to the README.

## 0.1.0

- First release: Chrome-style dropdown, encrypted storage, biometric check,
  save prompts and password manager.
