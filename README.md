# vault_fill

Add a Chrome-style saved-login list to your Android or iOS login screen. Your
user taps the email field, picks an account, and both fields are filled in.

![Filling in a saved login, then saving a new one](screenshots/demo.gif)

- Floating card or bottom sheet, in dark or light colors
- Encrypted storage, or your own storage
- Optional face, fingerprint or device PIN check
- "Save password?" prompt and built-in password manager

**Contents:** [How it works](#how-it-works) · [Install](#install) ·
[Quick start](#quick-start) ·
[Screens and code](#screens-and-code) · [Phone setup](#phone-setup) ·
[Common tasks](#common-tasks) ·
[Shared devices](#shared-devices) · [Options](#options) ·
[Security limits](#security-limits) · [Problems and fixes](#problems-and-fixes)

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
Your onAutofillComplete runs
```

There are three parts to remember:

| Part | Its job |
| --- | --- |
| `VaultFill` | Opens the vault and saves logins |
| `VaultFillGroup` | Links the email field to the password field |
| `VaultFillField` | Wraps one text field and shows the list |

Logins stay on the phone. This package does not send them anywhere.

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
        type: VaultFieldType.password,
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
does not matter.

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

Use `VaultThemeMode.system` to follow the phone's setting instead.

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
  // The login was saved or updated.
}
```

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

Use `minSdk` 24 or newer. In `android/app/src/main/AndroidManifest.xml`, turn
off backup, because backed-up encrypted data cannot be read on another phone:

```xml
<application android:allowBackup="false">
```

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

Follow the phone's light or dark setting:

```dart
VaultFillGroup(
  themeMode: VaultThemeMode.system,
  // ...your other settings
)
```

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
someone can unlock the device, not which staff member is using it.

## The phone's own password manager

vault_fill doesn't replace Apple Passwords or Google Password Manager, and it
can't read them. Neither system lets apps read the saved passwords.

You can offer both. Give your fields `autofillHints` and wrap them in an
`AutofillGroup`, and the phone also suggests its own saved logins. If you
want only vault_fill's list and save prompt, set `autofillHints: null` on
your fields.

The vault_fill list and save prompt look and work the same on iOS and
Android, because Flutter draws them.

## Options

### Storage: `VaultSecurityConfig`

| Choice | What it does |
| --- | --- |
| `.encrypted()` (default) | Uses encrypted device storage. |
| `.biometricProtected()` | Also checks the user before filling or showing a password. |
| `.custom(adapter: ...)` | Uses your own `VaultStorageAdapter`. |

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
| `themeMode` | `dark` | `dark`, `light` or `system` |
| `style` | Chrome look | See the next table |
| `controller` | `VaultFill.controller` | The vault to use |
| `onAutofillComplete` | none | Called after both fields are filled |
| `onAuthenticationFailed` | none | Called when the user check does not pass |
| `onError` | reported to Flutter | Called when storage fails |
| `onManagePasswords` | built-in manager | Replaces the password manager |

### Look: `VaultDropdownStyle`

| Setting | Default |
| --- | --- |
| `palette` | Chosen by `themeMode` |
| `borderRadius` | `12` |
| `elevation` | `8` |
| `maxVisibleItems` | `4` |
| `itemHeight` | `72` |
| `width` | Same as the field |
| `gap` | `4` |
| `showCaret` | `true` |
| `showManageFooter` | `true` |
| `manageLabel` | `Manage passwords...` |
| `usernameStyle`, `domainStyle`, `passwordStyle` | Chrome look |
| `itemBuilder` | Built-in row |
| `openDuration` | 180 milliseconds |

### Save prompt: `VaultSavePrompt`

| Choice | What it does |
| --- | --- |
| `banner` (default) | Card at the top of the screen |
| `bottomSheet` | Sheet at the bottom |
| `dialog` | Dialog in the middle |
| `silent` | Saves without asking, even after "Never" |

Users can undo "Never" in the password manager.

## Security limits

- The biometric check is done by the app. It does not add a second layer of
  encryption, so a person who fully controls the device may get around it.
- On iOS, Keychain data can remain after the app is deleted. Call
  `VaultFill.clear()` on first launch if you do not want that.
- Filled passwords are plain text in your `TextEditingController`.

## Problems and fixes

| Problem | Fix |
| --- | --- |
| The list does not appear | Save a login first. Use the same `domain` when saving and filling. |
| "No VaultFillGroup found" | Put `VaultFillGroup` above every `VaultFillField`. |
| Fields stay empty in biometric mode | Set up a screen lock on the phone, and check the phone setup above. Use `onAuthenticationFailed` to see why. |
| The save prompt does not appear | The login is already saved, or the user chose "Never". Undo "Never" in the password manager. |
| The phone shows its own popup too | Set `autofillHints: null` on your text fields. |

## Example

The `example` folder has two apps:

```sh
cd example
flutter run -t lib/simple_example.dart   # smallest example
flutter run                              # demo with all options
```
