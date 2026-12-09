# vault_fill

Add a Chrome-style saved-login list to your Android or iOS login screen. Your
user taps the email field, picks an account, and both fields are filled in.

![Filling in a saved login, then saving a new one](screenshots/demo.gif)

- Floating card or bottom sheet that follows your app's light or dark theme
- Encrypted storage, or your own storage
- Optional face, fingerprint or device PIN check
- "Save password?" prompt and built-in password manager
- Every piece of text can be translated

**Contents:** [How it works](#how-it-works) · [Install](#install) ·
[Quick start](#quick-start) ·
[Screens and code](#screens-and-code) · [Phone setup](#phone-setup) ·
[Common tasks](#common-tasks) ·
[Colors and translations](#colors-and-translations) ·
[Shared devices](#shared-devices) · [Android backup](#android-backup) ·
[Options](#options) · [Testing](#testing) ·
[Security limits](#security-limits) · [Problems and fixes](#problems-and-fixes) ·
[Upgrading from 0.2](#upgrading-from-02)

Every class, method and setting is described in the
[full API reference](https://github.com/abdullahawan123/Vault-Fill-Flutter-Package/blob/main/doc/API.md).

## How it works

**The first time, the login is saved:**

```text
User types email and password
            |
Your app checks them with your server
            |
You call VaultFill.promptToSave(...)
            |
   "Save password?" appears
      |              |
     Save          Never
      |              |
 Login is        This domain is
 encrypted       not asked again
 on the phone
```

**The next time, the login is filled in:**

```text
User taps the email field
            |
Saved logins appear, and typing filters them
            |
User picks one
            |
Biometric check (only if you turned it on)
            |
Both fields are filled in
            |
Your onAutofillComplete runs (without the password)
```

There are three parts to remember:

| Part | Its job |
| --- | --- |
| `VaultFill` | Opens the vault and saves logins |
| `VaultFillGroup` | Links the email field to the password field |
| `VaultFillField` | Wraps one text field and shows the list |

Logins stay on the phone. This package does not send them anywhere.
Listing logins never decrypts a password; filling one decrypts only that one.

## Install

```sh
flutter pub add vault_fill
```

You need Flutter 3.50 or newer. The package uses `material_ui`, so your app
should import `package:material_ui/material_ui.dart`.

## Quick start

1. Set up the vault:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await VaultFill.initialize();
  runApp(const MyApp());
}
```

2. Wrap your form and fields:

```dart
VaultFillGroup(
  domain: 'example.com',
  usernameController: email,
  passwordController: password,
  onAutofillComplete: (login) => signIn(),
  child: Column(
    children: [
      VaultFillField(child: TextFormField(controller: email)),
      VaultFillField(
        child: TextFormField(controller: password, obscureText: true),
      ),
    ],
  ),
)
```

3. Offer to save after a successful login:

```dart
await VaultFill.promptToSave(
  context,
  domain: 'example.com',
  username: email.text,
  password: password.text,
);
```

If a login with the same domain and username exists, it is updated. Letter case
does not matter. Each field must use the controller you gave the group; the
field that uses `passwordController` is treated as the password field.

`domain` is cleaned up for you: `https://user@www.Example.com:443/login`
becomes `example.com`. Subdomains such as `m.example.com` count as separate
sites.

See the [full example](example/example.md), ready to copy and run.

## Screens and code

In these examples, `email` and `password` are your own
`TextEditingController`s, and `loginForm` is your own form with each field
wrapped in a `VaultFillField`, as in the quick start.

### Floating card

Saved logins appear under the field. This is the default.

<img src="https://raw.githubusercontent.com/abdullahawan123/Vault-Fill-Flutter-Package/main/screenshots/dropdown_dark.png" width="280" alt="Saved logins in a dark floating card">

```dart
VaultFillGroup(
  domain: 'example.com',
  usernameController: email,
  passwordController: password,
  child: loginForm,
)
```

### Light theme

By default the list follows your app's own light or dark theme. Pick a fixed
mode, or `VaultThemeMode.system` to follow the phone's setting instead.

<img src="https://raw.githubusercontent.com/abdullahawan123/Vault-Fill-Flutter-Package/main/screenshots/dropdown_light.png" width="280" alt="Saved logins in a light floating card">

```dart
VaultFillGroup(
  domain: 'example.com',
  usernameController: email,
  passwordController: password,
  themeMode: VaultThemeMode.light,
  child: loginForm,
)
```

### Bottom sheet

Use `VaultDisplayMode.adaptive` to show the sheet only on narrow screens.

<img src="https://raw.githubusercontent.com/abdullahawan123/Vault-Fill-Flutter-Package/main/screenshots/bottom_sheet.png" width="280" alt="Saved logins in a bottom sheet">

```dart
VaultFillGroup(
  domain: 'example.com',
  usernameController: email,
  passwordController: password,
  displayMode: VaultDisplayMode.bottomSheet,
  child: loginForm,
)
```

### Save prompt

Call this after your server accepts the login.

<img src="https://raw.githubusercontent.com/abdullahawan123/Vault-Fill-Flutter-Package/main/screenshots/save_prompt.png" width="280" alt="The save password question">

```dart
final result = await VaultFill.promptToSave(
  context,
  domain: 'example.com',
  username: email.text,
  password: password.text,
  prompt: VaultSavePrompt.banner, // or bottomSheet, dialog, silent
);

if (result == VaultSaveResult.saved) {
  showSavedMessage();
}
```

You can leave the login screen right away, without awaiting the result. The
prompt stays on screen.

| Result | Meaning |
| --- | --- |
| `saved` | Saved or updated |
| `unchanged` | Already saved, so nothing was asked |
| `never` | The user chose "Never" for this site, now or earlier |
| `dismissed` | Closed, or timed out |
| `authenticationUnavailable` | A check is needed before filling, but this phone has no screen lock, so nothing was saved |

### Password manager

Users can copy an email, show a password or delete a login.

<img src="https://raw.githubusercontent.com/abdullahawan123/Vault-Fill-Flutter-Package/main/screenshots/manager.png" width="280" alt="The built-in password manager">

```dart
TextButton(
  onPressed: () => VaultFill.showManager(context),
  child: const Text('Manage passwords'),
)
```

### Biometric check

Ask for a face, fingerprint or device PIN before filling. Do the
[phone setup](#phone-setup) first.

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await VaultFill.initialize(
    security: const VaultSecurityConfig.biometricProtected(),
  );
  runApp(const MyApp());
}
```

## Phone setup

### Android

Use `minSdk` 24 or newer, and see [Android backup](#android-backup).

Only if you use the biometric check, also do these three things:

1. Add this line above `<application>` in `AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.USE_BIOMETRIC"/>
```

2. Change `MainActivity.kt`, keeping your own `package` line at the top:

```kotlin
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity()
```

3. For Android 8 and older, change the `LaunchTheme` line in
   `res/values/styles.xml` and `res/values-night/styles.xml`:

```xml
<style name="LaunchTheme" parent="Theme.AppCompat.DayNight.NoActionBar">
```

### iOS

If you use the biometric check, add this to `ios/Runner/Info.plist`:

```xml
<key>NSFaceIDUsageDescription</key>
<string>Verify it's you before a saved password is used.</string>
```

If saved logins do not stay saved, open the app in Xcode and add **Keychain
Sharing** under **Signing & Capabilities**.

## Common tasks

Use a bottom sheet on phones and a floating card on tablets:

```dart
VaultFillGroup(
  displayMode: VaultDisplayMode.adaptive,
  // ...your other settings
)
```

Follow the phone's light or dark setting instead of your app's:

```dart
VaultFillGroup(
  themeMode: VaultThemeMode.system,
  // ...your other settings
)
```

Set colors, style and text for every screen at once: see
[Colors and translations](#colors-and-translations).

Save without asking:

```dart
await VaultFill.save(
  domain: 'example.com',
  username: email.text,
  password: password.text,
);
```

Delete everything, for example when the user deletes their account:

```dart
await VaultFill.clear();
```

## Several accounts

Every login saved for the same `domain` appears in the list, most recently
used first. The list narrows as the user types in the email field. Saving the
same email again updates it instead of adding a second row.

## When a password changes

You don't need extra code. After the next successful sign-in, call
`promptToSave` as usual. If the password is new, the prompt asks
**Update password?** and replaces the old one.

If your server rejects a filled-in password, you can delete that login so it
isn't offered again:

```dart
await VaultFill.forget(domain: 'example.com', username: email.text);
```

Users can also delete logins themselves in the password manager.

## Colors and translations

Put a `VaultFillTheme` in `MaterialApp.builder`, and every list, save prompt
and password manager uses it:

```dart
MaterialApp(
  builder: (context, child) => VaultFillTheme(
    palette: VaultPalette.fromColorScheme(Theme.of(context).colorScheme),
    strings: const VaultFillStrings(
      savePasswordTitle: 'Passwort speichern?',
      save: 'Speichern',
      never: 'Nie',
    ),
    child: child!,
  ),
  home: const LoginPage(),
)
```

- Without a palette, vault_fill uses Chrome's light or dark colors and
  follows your app's theme. `VaultPalette.fromColorScheme` uses your app's
  own colors instead.
- `VaultFillStrings` holds every piece of text, including the message in the
  face or fingerprint prompt. Any string you leave out stays in English.
- A setting passed to a widget or method wins over the theme.
- Right-to-left languages are supported: the list, its arrow and the banner
  mirror.

Your theme can change at any time, through Provider, Riverpod, Bloc or
`setState`. vault_fill reads it each time it draws, so you don't need any
extra state management.

## Shared devices

vault_fill works well on one device used by many people, such as a staff app
on a store tablet. Logins stay inside your app, not in one person's Apple or
Google account. They are stored in the iOS Keychain or in Android storage
encrypted with the Android Keystore.

When someone signs out, delete their login:

```dart
await VaultFill.forget(domain: 'example.com', username: currentUser.email);
```

At the end of a shift, delete every login but keep the "Never" choices:

```dart
await VaultFill.clear(keepNeverChoices: true);
```

To keep stores or teams apart, give each one its own vault:

```dart
await VaultFill.initialize(
  security: const VaultSecurityConfig.encrypted(namespace: 'store-42'),
);
```

The biometric check uses the device's own screen lock. It confirms that
someone can unlock the device, not which staff member is using it. To ask
for a staff PIN instead, implement `VaultAuthenticator` with your own PIN
screen and pass it as `authenticator`.

Two vault controllers on the same namespace see each other's changes. This
works inside one isolate. Code in a background isolate, such as a WorkManager
task or a push message handler, has its own copy; call
`VaultFill.controller.reload()` when your app comes back to the foreground.

## Android backup

Android's Auto Backup can copy encrypted data to a new phone, but not the key
that decrypts it. vault_fill then reports damaged data
(see [Damaged data](#damaged-data)). Either turn backup off:

```xml
<application android:allowBackup="false">
```

or keep backup on and leave out only the encrypted storage. Create
`android/app/src/main/res/xml/backup_rules.xml`:

```xml
<?xml version="1.0" encoding="utf-8"?>
<full-backup-content>
  <exclude domain="sharedpref" path="FlutterSecureStorage.xml"/>
  <exclude domain="sharedpref" path="FlutterSecureKeyStorage.xml"/>
</full-backup-content>
```

and `android/app/src/main/res/xml/data_extraction_rules.xml` for Android 12
and newer:

```xml
<?xml version="1.0" encoding="utf-8"?>
<data-extraction-rules>
  <cloud-backup>
    <exclude domain="sharedpref" path="FlutterSecureStorage.xml"/>
    <exclude domain="sharedpref" path="FlutterSecureKeyStorage.xml"/>
  </cloud-backup>
  <device-transfer>
    <exclude domain="sharedpref" path="FlutterSecureStorage.xml"/>
    <exclude domain="sharedpref" path="FlutterSecureKeyStorage.xml"/>
  </device-transfer>
</data-extraction-rules>
```

Then point to both in `AndroidManifest.xml`:

```xml
<application
  android:fullBackupContent="@xml/backup_rules"
  android:dataExtractionRules="@xml/data_extraction_rules">
```

## Damaged data

If the saved logins can't be read, `VaultFill.initialize` throws a
`VaultStorageException` whose `isCorrupted` is true. Start again with an
empty vault:

```dart
try {
  await VaultFill.initialize();
} on VaultStorageException catch (error) {
  if (!error.isCorrupted) rethrow;
  await VaultFill.resetCorruptedVault();
}
```

or let vault_fill do it:

```dart
await VaultFill.initialize(onCorrupted: VaultOnCorrupted.resetSilently);
```

If only one login is damaged, it is removed when it is used, the error goes
to `onError`, and the other logins keep working.

## Logins left after reinstalling

iOS keeps Keychain data after an app is deleted. To start fresh after a
reinstall:

```dart
await VaultFill.initialize(clearOnReinstall: true);
```

This keeps a small marker outside the encrypted storage. When the marker is
missing, the vault is cleared once. It is off by default because, turned on
in an update of an existing app, it also clears logins saved before that
update once.

## The phone's own password manager

vault_fill doesn't replace Apple Passwords or Google Password Manager, and it
can't read them. Neither system lets apps read the saved passwords.

You can offer both. Give your fields `autofillHints` and wrap them in an
`AutofillGroup`, and the phone also suggests its own saved logins. The iOS
QuickType bar or the Android autofill popup can then show at the same time as
vault_fill's list. If you want only vault_fill's list and save prompt, set
`autofillHints: null` on your fields.

The vault_fill list and save prompt look and work the same on iOS and
Android, because Flutter draws them.

## Options

### Storage: `VaultSecurityConfig`

| Choice | What it does |
| --- | --- |
| `.encrypted()` (default) | Uses encrypted device storage. Set `authenticateOnFill` or `authenticateOnReveal` to check the user for just one of them. |
| `.biometricProtected()` | Also checks the user before filling or showing a password. |
| `.custom(adapter: ...)` | Uses your own `VaultStorageAdapter`. |

All three take `protectRevealedPasswords` (default `true`): while the password
manager shows a password, Android blocks screenshots and screen recording,
and iOS hides it when the screen is recorded or a screenshot is taken.

On platforms other than Android and iOS, the built-in modes keep logins in
memory only, and say so once in the console.

```dart
await VaultFill.initialize(
  security: const VaultSecurityConfig.biometricProtected(
    authenticator: LocalVaultAuthenticator(biometricOnly: true),
  ),
);
```

### Form: `VaultFillGroup`

| Setting | Default | What it does |
| --- | --- | --- |
| `displayMode` | `overlay` | `overlay`, `bottomSheet` or `adaptive` |
| `compactBreakpoint` | `600` | Below this width, `adaptive` uses a bottom sheet |
| `themeMode` | `app` | `app` (your app's theme), `dark`, `light` or `system` (the phone's) |
| `style` | Chrome look | See the next table |
| `controller` | `VaultFill.controller` | The vault to use |
| `onAutofillComplete` | none | Called after both fields are filled, with the login without its password. `TextField.onChanged` is not called by a fill. |
| `onAuthenticationFailed` | none | Called when the user check does not pass |
| `onError` | reported to Flutter | Called when storage fails |
| `onManagePasswords` | built-in manager | Replaces the password manager |

### Look: `VaultDropdownStyle`

| Setting | Default |
| --- | --- |
| `palette` | Chosen by `themeMode`; `VaultPalette.fromColorScheme` matches your app |
| `borderRadius` | `12` |
| `elevation` | `8` |
| `maxVisibleItems` | `4` |
| `itemHeight` | `72` |
| `width` | Same as the field |
| `gap` | `4` |
| `showCaret` | `true` |
| `showManageFooter` | `true` |
| `usernameStyle`, `domainStyle`, `passwordStyle` | Chrome look |
| `itemBuilder` | Built-in row |
| `openDuration` | 180 milliseconds |

### Save prompt: `VaultSavePrompt`

| Choice | What it does |
| --- | --- |
| `banner` (default) | Card at the top of the screen |
| `bottomSheet` | Sheet at the bottom |
| `dialog` | Dialog in the middle |
| `silent` | Saves without asking, unless the user chose "Never" |

Pass `ignoreNever: true` to save or ask even after "Never". Users can undo
"Never" in the password manager.

## Testing

Use the helpers in `package:vault_fill/testing.dart`:

```dart
import 'package:vault_fill/testing.dart';
import 'package:vault_fill/vault_fill.dart';

final vault = VaultFillController(
  security: VaultSecurityConfig.biometricProtected(
    authenticator: FakeVaultAuthenticator(VaultAuthResult.success),
  ),
  storage: InMemoryVaultStorage(),
);
```

Pass `vault` as `controller` to your widgets. Call `await vault.ensureLoaded()`
before you call `vault.search`. Leave `clearOnReinstall` off in widget tests,
because it waits for the native plugin.

## Security limits

- The biometric check is done by the app. It does not add a second layer of
  encryption, so a person who fully controls the device may get around it.
- On iOS, Keychain data can remain after the app is deleted. See
  [Logins left after reinstalling](#logins-left-after-reinstalling).
- Filled passwords are plain text in your `TextEditingController`.
- Only usernames can be copied in the password manager. Passwords never
  reach the clipboard.
- The check proves that someone can unlock the phone, not who they are.

## Problems and fixes

| Problem | Fix |
| --- | --- |
| The list does not appear | Save a login first. Use the same `domain` when saving and filling. |
| "No VaultFillGroup found" | Put `VaultFillGroup` above every `VaultFillField`. |
| Fields stay empty in biometric mode | Set up a screen lock on the phone, and check the phone setup above. Use `onAuthenticationFailed` to see why. |
| The save prompt does not appear | The login is already saved, or the user chose "Never". Undo "Never" in the password manager. |
| The phone shows its own popup too | Set `autofillHints: null` on your text fields. |
| `StateError: VaultFill.controller was used before VaultFill.initialize()` | Call `await VaultFill.initialize()` before `runApp`, or pass a `controller`. |
| `VaultStorageException` with `isCorrupted` | See [Damaged data](#damaged-data). |
| Save result is `authenticationUnavailable` | The phone has no screen lock, and your settings need a check before filling. |
| "The text field inside this VaultFillField does not use either of the VaultFillGroup's controllers" | Pass the group's `usernameController` or `passwordController` to the field. |

## Example

The `example` folder has two apps:

```sh
cd example
flutter run -t lib/simple_example.dart   # smallest example
flutter run                              # demo with all options
```

## Upgrading from 0.2

Saved logins move to the new storage layout by themselves the first time the
vault opens. These changes may need code changes:

| 0.2 | 0.3 |
| --- | --- |
| `VaultFill.controller` worked before `initialize` | Throws in debug mode. Call `initialize` first. |
| Default `themeMode` was `dark` | Default is `app`. Pass `VaultThemeMode.dark` to keep the old look. |
| `onAutofillComplete` and `save` gave the password | They give the login without its password. Read the password from your controller. |
| `VaultCredential.toJson` included the password | Use `toJsonWithPassword` when you need it. |
| `VaultCredential ==` compared every field | It compares the `id`. Use `contentEquals` for every field. |
| `silent` saved after "Never" | Respects "Never". Pass `ignoreNever: true` for the old behavior. |
| `switch` on `VaultThemeMode` or `VaultSaveResult` | Add `app` and `authenticationUnavailable`. |
| `VaultManagerSheet(palette:)` defaulted to dark | Defaults to your app's theme. |
| `authenticationReason` was a `String` | It is `String?`; null uses `VaultFillStrings.authenticationReason`. |

See the [changelog](CHANGELOG.md) for everything else.
