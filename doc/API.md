# vault_fill API reference

This page lists everything the package offers, as of version 0.3.0. For a
quick start, screenshots and phone setup, see the [README](../README.md).

```dart
import 'package:vault_fill/vault_fill.dart';
import 'package:vault_fill/testing.dart'; // only in tests
```

## Contents

- [What the package does](#what-the-package-does)
- [How the parts fit together](#how-the-parts-fit-together)
- [VaultFill: one-call shortcuts](#vaultfill-one-call-shortcuts)
- [VaultFillGroup: the login form](#vaultfillgroup-the-login-form)
- [VaultFillField: one text field](#vaultfillfield-one-text-field)
- [VaultManagerSheet: the password manager](#vaultmanagersheet-the-password-manager)
- [VaultFillController: the vault itself](#vaultfillcontroller-the-vault-itself)
- [VaultCredential: one saved login](#vaultcredential-one-saved-login)
- [VaultSecurityConfig: storage and security](#vaultsecurityconfig-storage-and-security)
- [Authentication](#authentication)
- [Storage](#storage)
- [Theme, style and text](#theme-style-and-text)
- [Enums](#enums)
- [Testing helpers](#testing-helpers)
- [Behavior you get without writing code](#behavior-you-get-without-writing-code)
- [Errors](#errors)
- [Limits](#limits)

## What the package does

vault_fill adds a Chrome-style list of saved logins to a Flutter login screen
on Android and iOS.

1. The user taps the email or password field, and a card shows the saved
   logins for this site or app.
2. The user taps one, and both fields are filled. If you ask for it, a face,
   fingerprint or device PIN check runs first.
3. After a successful sign-in, you ask "Save password?". The answer is stored
   in encrypted device storage.
4. The user can view, copy, reveal and delete saved logins in a built-in
   password manager.

It works with your existing `TextField` or `TextFormField`. Your fields keep
their own decoration, validation, controllers and focus nodes.

## How the parts fit together

```text
VaultFill.initialize()            sets up the shared vault before runApp
        │
        ▼
VaultFillController               loads, saves, searches, unlocks, deletes
        │   uses
        ├── VaultSecurityConfig   which storage, and when to ask for a check
        │       ├── VaultStorageAdapter   SecureVaultStorage, InMemoryVaultStorage or yours
        │       └── VaultAuthenticator    LocalVaultAuthenticator or yours
        │
        ▼
VaultFillTheme (optional)         colors, list style and text for everything below
        │
VaultFillGroup                    one login form: domain + the two text controllers
   ├── VaultFillField             the field using usernameController: filters as the user types
   └── VaultFillField             the field using passwordController: closes when the user types

VaultFill.promptToSave()          "Save password?" after a sign-in
VaultFill.showManager()           the saved-passwords screen
```

A minimal login screen:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await VaultFill.initialize();
  runApp(const MyApp());
}

VaultFillGroup(
  domain: 'myapp.com',
  usernameController: _email,
  passwordController: _password,
  child: Column(
    children: [
      VaultFillField(child: TextField(controller: _email)),
      VaultFillField(
        child: TextField(controller: _password, obscureText: true),
      ),
    ],
  ),
)

// After the server accepts the login:
await VaultFill.promptToSave(
  context,
  domain: 'myapp.com',
  username: _email.text,
  password: _password.text,
);
```

## VaultFill: one-call shortcuts

`VaultFill` is a set of static methods. Each one works on the shared
controller unless you pass your own `controller`.

### `VaultFill.controller`

```dart
static VaultFillController get controller
```

The shared vault, used wherever you don't pass your own controller.

Call `initialize` first. In debug mode, reading it before then throws a
`StateError`, so that a vault with weaker settings is never created by
accident. In release mode an encrypted vault is created and the mistake is
reported once to `FlutterError.reportError`.

### `VaultFill.isInitialized`

```dart
static bool get isInitialized
```

Whether `initialize` has set up the shared controller.

### `VaultFill.initialize`

```dart
static Future<void> initialize({
  VaultSecurityConfig security = const VaultSecurityConfig.encrypted(),
  VaultOnCorrupted onCorrupted = VaultOnCorrupted.throwError,
  bool clearOnReinstall = false,
})
```

Creates the shared controller and loads the saved logins. Call it once before
`runApp`, after `WidgetsFlutterBinding.ensureInitialized()`.

- **Called again with the same `security`:** nothing changes.
- **Called again with different settings:** the old controller is replaced
  and disposed. Every `VaultFillGroup` and `VaultManagerSheet` using the
  shared controller switches to the new one, so stricter settings apply at
  once.
- **`onCorrupted`:** when the saved logins can't be read, `throwError` throws
  a `VaultStorageException` whose `isCorrupted` is true; `resetSilently`
  deletes this vault's data and starts empty.
- **`clearOnReinstall`:** iOS keeps Keychain data after the app is deleted,
  and Android can restore it from a backup. This keeps a marker outside the
  encrypted storage (iOS `UserDefaults`, Android's no-backup folder) and
  clears the vault once when the marker is missing. It is off by default
  because, turned on in an update of an existing app, it also clears logins
  saved before that update once. It only applies to the built-in encrypted
  storage, and does nothing where the native plugin isn't available.

```dart
await VaultFill.initialize(
  security: const VaultSecurityConfig.biometricProtected(),
  onCorrupted: VaultOnCorrupted.resetSilently,
);
```

### `VaultFill.resetCorruptedVault`

```dart
static Future<void> resetCorruptedVault({VaultFillController? controller})
```

Deletes all of the vault's data, even when it can't be read. Use it after a
`VaultStorageException` whose `isCorrupted` is true.

### `VaultFill.save`

```dart
static Future<VaultCredential> save({
  required String domain,
  required String username,
  required String password,
  String? displayName,
  VaultFillController? controller,
})
```

Saves a login without asking the user, and returns it **without its
password**. If the same domain and username are already saved, the password
is updated and the first save time is kept. A `displayName` replaces the
saved one; `null` keeps it.

Throws `ArgumentError` if the domain doesn't name a site, or the username or
password is empty. The password is never included in the error.

### `VaultFill.promptToSave`

```dart
static Future<VaultSaveResult> promptToSave(
  BuildContext context, {
  required String domain,
  required String username,
  required String password,
  String? displayName,
  VaultSavePrompt prompt = VaultSavePrompt.banner,
  VaultThemeMode? themeMode,
  VaultPalette? palette,
  Duration duration = const Duration(seconds: 12),
  bool ignoreNever = false,
  VaultFillController? controller,
})
```

Asks the user whether to save a login. Call it after the server has accepted
the sign-in. Bad input throws `ArgumentError` before anything is shown.

| Situation | What happens | Returns |
|---|---|---|
| The same username and password are already saved | Nothing is shown. The login's "last used" time is updated. | `unchanged` |
| The user chose "Never" for this domain before | Nothing is shown, unless `ignoreNever` is true. | `never` |
| A check is needed before filling and the device can't run it | Nothing is shown or saved, because the login could never be filled. | `authenticationUnavailable` |
| The username is saved with a different password | Asks "Update password?" | `saved`, `never` or `dismissed` |
| The login is new | Asks "Save password?" | `saved`, `never` or `dismissed` |
| `prompt` is `VaultSavePrompt.silent` | Saves without asking. | `saved` |

- **Save or Update** stores the login.
- **Never** stops prompts for this domain. The user can undo it in the
  password manager.
- **Close**, or the banner timing out after `duration`, stores nothing.

Everything needed from `context` (the root navigator, colors and text) is
read before the first wait. You can leave the login screen right away
without awaiting the result; the prompt is shown on the root navigator and
stays on screen. Only the banner uses `duration`, and a new banner replaces
an old one.

```dart
unawaited(VaultFill.promptToSave(
  context,
  domain: 'myapp.com',
  username: email,
  password: password,
  prompt: VaultSavePrompt.bottomSheet,
));
Navigator.of(context).pushReplacementNamed('/home');
```

### `VaultFill.forget`

```dart
static Future<bool> forget({
  required String domain,
  required String username,
  VaultFillController? controller,
})
```

Deletes one saved login. Returns `true` if it was there. Use it when someone
signs out of a shared device, or when the server rejects a saved password.

### `VaultFill.clear`

```dart
static Future<void> clear({
  bool keepNeverChoices = false,
  VaultFillController? controller,
})
```

Deletes every saved login in this vault. "Never" choices are deleted too,
unless `keepNeverChoices` is `true`; keeping them happens in one storage
step. Other namespaces are not touched.

### `VaultFill.showManager`

```dart
static Future<void> showManager(
  BuildContext context, {
  VaultThemeMode? themeMode,
  VaultPalette? palette,
  String? domain,
  VaultFillController? controller,
})
```

Opens the password manager as a bottom sheet. Pass `domain` to show only that
site's logins. The future completes when the sheet closes. See
[VaultManagerSheet](#vaultmanagersheet-the-password-manager).

## VaultFillGroup: the login form

```dart
const VaultFillGroup({
  Key? key,
  required String domain,
  required TextEditingController usernameController,
  required TextEditingController passwordController,
  required Widget child,
  VaultFillController? controller,
  VaultThemeMode? themeMode,
  VaultDropdownStyle? style,
  VaultDisplayMode displayMode = VaultDisplayMode.overlay,
  double compactBreakpoint = 600,
  ValueChanged<VaultCredential>? onAutofillComplete,
  ValueChanged<VaultAuthResult>? onAuthenticationFailed,
  void Function(Object error, StackTrace stackTrace)? onError,
  VoidCallback? onManagePasswords,
})
```

Links a username field and a password field, so that picking a saved login
fills both. Put it above your form, with `VaultFillField`s anywhere below it.
It loads the saved logins when it first appears.

| Setting | What it does |
|---|---|
| `domain` | The site or app whose logins are offered, such as `myapp.com`. It is normalized; see [`normalizeDomain`](#vaultcredential-one-saved-login). In debug mode, a domain that normalizes to nothing fails an assert. |
| `usernameController` | The controller of your email, username or ID field. |
| `passwordController` | The controller of your password field. |
| `child` | Your form. |
| `controller` | A vault other than the shared one. When null, the group follows `VaultFill.controller`, also when `initialize` replaces it. |
| `themeMode` | `app`, `dark`, `light` or `system`. When null, the nearest `VaultFillTheme` decides, otherwise `app`. |
| `style` | Size, shape and row layout of the list. When null, the nearest `VaultFillTheme`'s style. See [VaultDropdownStyle](#vaultdropdownstyle). |
| `displayMode` | `overlay` (a card under the field), `bottomSheet`, or `adaptive`. |
| `compactBreakpoint` | With `adaptive`, screens narrower than this, in logical pixels, use a bottom sheet. |
| `onAutofillComplete` | Called after both fields are filled, with the login **without its password**. The password is already in `passwordController`. A fill sets the controllers directly, so `TextField.onChanged` is not called. |
| `onAuthenticationFailed` | Called with `denied` or `unavailable` when a required check doesn't pass. |
| `onError` | Called when storage fails, including when one damaged login is removed. When it isn't set, errors go to `FlutterError.reportError`. |
| `onManagePasswords` | Replaces the built-in manager when the user taps "Manage passwords...". |

### `VaultFillGroup.of`

```dart
static VaultFillGroupState of(BuildContext context)
```

Returns the nearest group above `context`. Throws a `FlutterError` if there is
none.

### `VaultFillGroupState`

| Member | What it does |
|---|---|
| `VaultFillController vault` | The vault this group uses. |
| `bool isFilling` | Whether a fill is running right now, for example while the face check is open. Always resets, even when the check throws. |
| `VaultPalette resolvePalette(BuildContext context)` | The colors this group uses right now. |
| `VaultDropdownStyle resolveStyle(BuildContext context)` | The list style this group uses right now. |
| `Future<bool> fill(VaultCredential credential)` | Fills both fields with a login, after a check if one is required. Returns `false` if the check didn't pass, the login is gone (also when it was deleted during the check), storage failed, the shared vault changed during the check, or another fill is already running. Puts the cursor at the end of both fields, updates the login's "last used" time and calls `onAutofillComplete`. |
| `void openManager()` | Opens the password manager, or calls `onManagePasswords` if you set it. |

Use `fill` to build your own picker, such as a row of account buttons:

```dart
Widget accountButtons(BuildContext context) {
  final group = VaultFillGroup.of(context);
  final vault = group.vault;
  if (!vault.isLoaded) return const SizedBox.shrink();
  return Column(
    children: [
      for (final login in vault.search('myapp.com'))
        TextButton(
          onPressed: () => group.fill(login),
          child: Text(login.username),
        ),
    ],
  );
}
```

## VaultFillField: one text field

```dart
const VaultFillField({
  Key? key,
  required Widget child,
  VaultFieldType? type,
  bool enabled = true,
})
```

Adds the saved-login list to the text field in `child`. A `VaultFillGroup`
must be above it.

| Setting | What it does |
|---|---|
| `child` | Your `TextField` or `TextFormField`, or a widget that contains one. It must use the group's `usernameController` or `passwordController`; in debug mode another controller fails an assert. |
| `type` | `VaultFieldType.username` or `VaultFieldType.password`. When null, it is worked out from the field's controller: the group's `passwordController` means password, anything else means username. |
| `enabled` | Set to `false` to stop the list appearing, for example while signing in. |

How the field behaves:

- **When it opens.** The list opens when the field gets focus or is tapped,
  if this domain has saved logins and they have loaded.
- **Username field.** The list filters as the user types, matching any part
  of the username, without regard to letter case. Filtering uses the logins
  already in memory, so typing never reads storage.
- **Password field.** The list shows every login for the domain, and closes
  as soon as the user types a password, so it never covers the sign-in
  button.
- **Picking a login.** Fills both fields, puts the cursor at the end, and
  closes the list.
- **Closing.** The list closes when the user taps outside the field and list,
  presses Escape, picks a login, or moves focus away. It doesn't reopen by
  itself until the user taps the field again.
- **Keyboard.** While the list is open, the Up and Down arrows move the
  highlight, Enter picks the highlighted login, and Escape closes the list.
  While it is closed, every key goes to your text field as usual.
- **Placement.** The card sits under the field and flips above it when the
  on-screen keyboard leaves no room below. It hides while its field is
  scrolled out of view, follows the field as the page scrolls, and mirrors
  in right-to-left languages.
- **Bottom-sheet mode.** The logins open in a sheet instead of a card. After
  the sheet closes, focus returns to the field without the sheet reopening.
- **Live updates.** When a login is saved or deleted elsewhere, an open list
  updates at once.
- **Manage passwords...** The last row of the list opens the password
  manager. Hide the row with `VaultDropdownStyle(showManageFooter: false)`.
- **Leaving the page.** If the page is popped while the list is open, the
  list goes with it and nothing is left listening to the vault.

## VaultManagerSheet: the password manager

```dart
const VaultManagerSheet({
  Key? key,
  VaultFillController? controller,
  VaultThemeMode? themeMode,
  VaultPalette? palette,
  String? domain,
  ScrollController? scrollController,
})
```

A list of saved logins. Open it with `VaultFill.showManager` or
`VaultManagerSheet.show`, or place the widget in your own screen, such as a
settings page.

| Setting | What it does |
|---|---|
| `controller` | The vault to show. When null, the shared one, also after `initialize` replaces it. |
| `themeMode` | The colors when `palette` is null. When both are null, the nearest `VaultFillTheme` decides, otherwise `app`. |
| `palette` | Exact colors. |
| `domain` | Shows only this domain's logins. When `null`, every login is shown. |
| `scrollController` | Scrolls the list, for use inside a `DraggableScrollableSheet`. |

### `VaultManagerSheet.show`

```dart
static Future<void> show(
  BuildContext context, {
  VaultFillController? controller,
  VaultThemeMode? themeMode,
  VaultPalette? palette,
  String? domain,
})
```

Opens the manager as a draggable bottom sheet on the root navigator, keeping
the nearest `VaultFillTheme`. It starts at 65% of the screen height and can
be dragged up to 95%.

What the user can do in the manager:

- **Copy** a username. Passwords are never copied. On Android 13 and newer
  the copy is marked sensitive, so the system hides it in its clipboard
  preview. On iOS it stays on this device.
- **Show or hide** a password. A check runs first if `authenticateOnReveal`
  is on.
- **Delete** a login, after a "Delete this password?" confirmation.
- **Allow saving again** for a domain under "Never saved", which undoes a
  "Never" choice.

While a password is shown:

- It is hidden again as soon as the app stops being in the foreground
  (`inactive`, `hidden` or `paused`), so it doesn't appear in the app
  switcher.
- With `protectRevealedPasswords` on (the default), Android marks the window
  secure, which blocks screenshots and screen recording; the flag is removed
  when the last password is hidden, and a flag your app set itself is left
  alone. On iOS, passwords are hidden when the screen starts being recorded
  or mirrored and after a screenshot, and can't be shown while the screen is
  being recorded.
- Screen readers say "Password hidden" for hidden passwords instead of
  reading the dots.

Short messages such as "Copied …", "Deleted …" or "Screen lock or biometrics
are not set up on this device." appear inside the sheet for 3 seconds.

## VaultFillController: the vault itself

```dart
VaultFillController({
  VaultSecurityConfig security = const VaultSecurityConfig.encrypted(),
  VaultStorageAdapter? storage,
})
```

Loads, saves, searches and unlocks logins. It is a `ChangeNotifier`, so
listeners are called whenever the list of logins or "Never" choices changes.
Use your own controller for separate vaults, for tests, or with your own
state management.

`storage` overrides the storage that `security` would create, which is handy
in tests. With `VaultSecurityConfig.custom`, leave `storage` out or pass the
same adapter; two different ones fail an assert in debug mode.

Controllers that share storage (the same `SecureVaultStorage` namespace, or
the same adapter object) see each other's changes. This works within one
isolate. A background isolate, such as a WorkManager task or a push message
handler, has its own controllers; call `reload()` when you come back from
one.

### Properties

| Property | What it is |
|---|---|
| `VaultSecurityConfig security` | The settings this vault was created with. |
| `VaultStorageAdapter storage` | Where the logins are kept. |
| `List<VaultCredential> credentials` | Every saved login, most recently used first. **Passwords are empty.** The list can't be changed. |
| `Set<String> blockedDomains` | The domains for which the user chose "Never". |
| `bool isLoaded` | Whether the logins have been loaded at least once. |
| `bool isDisposed` | Whether `dispose` has been called. |
| `VaultAuthResult? lastAuthResult` | The result of the latest check run by `unlock` or `reveal`. `null` if no check ran. |

### Methods

| Method | What it does |
|---|---|
| `Future<void> ensureLoaded()` | Loads the logins if they aren't loaded yet. Calls made at the same time share one load. |
| `Future<void> reload()` | Loads the logins again. If loads overlap, only the newest result is kept, so a load that started before a save can't undo it. |
| `List<VaultCredential> search(String domain, [String query = ''])` | The logins for `domain` whose username contains `query`, without regard to letter case. Passwords are empty. Searches the logins already loaded: await `ensureLoaded()` first; in debug mode searching earlier fails an assert. |
| `Future<VaultCredential> save({domain, username, password, displayName})` | Saves or updates a login and returns it without its password. Keeps the first save time. A `displayName` replaces the saved one; `null` keeps it. Throws `ArgumentError` for empty values. |
| `Future<bool?> matchesSaved({domain, username, password})` | `true` if this exact password is saved for the login, `false` if a different one is, and `null` if the login isn't saved. |
| `Future<bool> canFill()` | `false` only when a check is needed before filling and the authenticator implements `VaultAvailabilityCheck` and says it can't run. |
| `Future<VaultCredential?> unlock(VaultCredential credential, {String? reason})` | Returns the login with its real password, for filling in. Runs a check first if `authenticateOnFill` is on. Only this login's password is read, after the check. Returns `null` if the check fails or the login is gone. |
| `Future<VaultCredential?> reveal(VaultCredential credential, {String? reason})` | Same as `unlock`, but for showing on screen. Uses `authenticateOnReveal`. |
| `Future<void> markUsed(VaultCredential credential)` | Sets the login's "last used" time to now, which moves it to the top of the list. |
| `Future<bool> forget({domain, username})` | Deletes one login by domain and username. Returns whether it existed. |
| `Future<void> delete(VaultCredential credential)` | Deletes one login. |
| `Future<bool> isBlocked(String domain)` | Whether the user chose "Never" for `domain`. |
| `Future<void> block(String domain)` | Stops save prompts for `domain`. Throws `ArgumentError` if it doesn't name a site. |
| `Future<void> unblock(String domain)` | Allows save prompts for `domain` again. |
| `Future<void> clear({bool keepNeverChoices = false})` | Deletes every login in this vault, and the "Never" choices unless `keepNeverChoices` is `true`. |
| `Future<void> resetCorrupted()` | Deletes all of this vault's data, even when it can't be read. |
| `void dispose()` | Stops the controller. Safe to call twice. Other methods throw a `StateError` afterwards. |

`reason` is the message in the check prompt. `VaultSecurityConfig.authenticationReason`
wins over it when set; if both are blank, the English default is used.

Listening for changes:

```dart
ListenableBuilder(
  listenable: VaultFill.controller,
  builder: (context, _) =>
      Text('${VaultFill.controller.credentials.length} saved'),
)
```

## VaultCredential: one saved login

```dart
VaultCredential({
  required String domain,
  required String username,
  required String password,
  String? displayName,
  DateTime? createdAt,
  DateTime? lastUsed,
})
```

| Member | What it is |
|---|---|
| `String domain` | The normalized domain, such as `example.com`. |
| `String username` | The username, with surrounding spaces removed. |
| `String password` | The password. **Empty** for logins listed by a controller or returned from a save; use `unlock` or `reveal` to get it. |
| `String? displayName` | An optional friendly name. |
| `DateTime createdAt` | When it was first saved. Defaults to now. |
| `DateTime lastUsed` | When it was last saved or filled. Defaults to now. |
| `String id` | A stable ID: the base64url form of the JSON list `[domain, username in lower case]`. Different logins can never share an ID, even with ports or colons in them. |
| `static String idFor(String domain, String username)` | The `id` a login for this domain and username would have. |
| `VaultCredential withoutPassword()` | A copy with an empty password. |
| `VaultCredential copyWith({password, displayName, clearDisplayName = false, createdAt, lastUsed})` | A copy with some values changed. `clearDisplayName: true` removes the display name. The domain and username can't change, because they make up the ID. |
| `Map<String, Object?> toJson()` | A JSON map **without** the password. Safe to log or send. Times are in UTC with microseconds. |
| `Map<String, Object?> toJsonWithPassword()` | A JSON map **including** the password. Only storage should use it. |
| `VaultCredential.fromJson(Map<String, Object?> json)` | Rebuilds a login from either map; the password is empty when the map has none. Reads 0.2 data too. Throws `FormatException` for a missing domain or username, or a value of the wrong type. |
| `bool contentEquals(VaultCredential other)` | Whether every field matches, including the password and the moments in time. |
| `==` and `hashCode` | Compare the `id` only, so two versions of the same login are equal. |
| `toString()` | Never includes the password, so it's safe to log. |
| `static String normalizeDomain(String value)` | Cleans up a domain; see below. |

`normalizeDomain` rules:

| Input | Result |
|---|---|
| `https://www.Example.com/login?x#y` | `example.com` (scheme, `www.`, path, query and fragment removed) |
| `https://user:pw@example.com` or `user@example.com` | `example.com` (user info is never kept) |
| `example.com.` | `example.com` (trailing dots removed) |
| `https://example.com:443`, `http://example.com:80` | `example.com` (default port for the scheme) |
| `http://example.com:443`, `localhost:8080`, `example.com:443` | port kept (not the default for the scheme, or no scheme) |
| `https://bücher.de`, `xn--bcher-kva.de`, `https://b%C3%BCcher.de` | `bücher.de` (international names in Unicode form) |
| `http://[::1]:8080` | `[::1]:8080` |
| `m.example.com` | `m.example.com` (subdomains are separate sites) |
| `com.example.app` | `com.example.app` (app IDs kept) |
| `''`, `'   '`, `https://`, `www.` | `''`, which `save`, `promptToSave` and `VaultFillGroup` refuse |

`kVaultPasswordMask` is the fixed-length dot string shown in place of a
hidden password. Its length doesn't depend on the real password.

## VaultSecurityConfig: storage and security

Pick one of three constructors. All three take `authenticator`,
`authenticationReason` and `protectRevealedPasswords`.

### `VaultSecurityConfig.encrypted` (default)

```dart
const VaultSecurityConfig.encrypted({
  String namespace = 'default',
  bool authenticateOnFill = false,
  bool authenticateOnReveal = false,
  VaultAuthenticator authenticator = const LocalVaultAuthenticator(),
  String? authenticationReason,
  bool protectRevealedPasswords = true,
})
```

Encrypted device storage. By default no check runs; turn on either check on
its own.

### `VaultSecurityConfig.biometricProtected`

```dart
const VaultSecurityConfig.biometricProtected({
  String namespace = 'default',
  VaultAuthenticator authenticator = const LocalVaultAuthenticator(),
  String? authenticationReason,
  bool protectRevealedPasswords = true,
})
```

Encrypted device storage, and a face, fingerprint or device PIN check before
every fill and every reveal.

### `VaultSecurityConfig.custom`

```dart
const VaultSecurityConfig.custom({
  required VaultStorageAdapter adapter,
  bool authenticateOnFill = false,
  bool authenticateOnReveal = false,
  VaultAuthenticator authenticator = const LocalVaultAuthenticator(),
  String? authenticationReason,
  bool protectRevealedPasswords = true,
})
```

Your own storage. Its data is only as safe as your adapter makes it.

### Fields and methods

| Member | What it is |
|---|---|
| `StorageMode mode` | `encrypted`, `biometricProtected` or `custom`. |
| `String namespace` | Keeps vaults apart. Two namespaces never share logins, so use one per store, tablet or user group. Not used by `custom`. |
| `VaultStorageAdapter? adapter` | Your storage, or `null` for the built-in modes. |
| `bool authenticateOnFill` | Whether a check runs before filling. |
| `bool authenticateOnReveal` | Whether a check runs before a password is shown. |
| `VaultAuthenticator authenticator` | What runs the check. |
| `String? authenticationReason` | The text in the system check prompt. When null or blank, `VaultFillStrings.authenticationReason` is used. |
| `bool protectRevealedPasswords` | Whether to block screenshots and recording while the manager shows a password. |
| `static const String defaultReason` | `"Verify it's you to use this password"`. |
| `VaultStorageAdapter createStorage()` | Returns the adapter, or a `SecureVaultStorage` for `namespace`. On platforms other than Android and iOS, the built-in modes return `InMemoryVaultStorage` and print a one-time note, so nothing is kept after the app closes. |
| `String reasonOr(String? fallback)` | `authenticationReason`, else `fallback`, else `defaultReason`, skipping blank ones. |
| `==` and `hashCode` | Compare by value; adapters compare by identity. |

## Authentication

### `VaultAuthenticator`

```dart
abstract interface class VaultAuthenticator {
  Future<VaultAuthResult> authenticate(String reason);
}
```

The check that runs before a fill or reveal. If it throws, vault_fill treats
the result as `unavailable`. Implement it to use your own check, such as an
in-app staff PIN screen:

```dart
class StaffPinAuthenticator implements VaultAuthenticator {
  const StaffPinAuthenticator(this.navigatorKey);
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Future<VaultAuthResult> authenticate(String reason) async {
    final context = navigatorKey.currentContext;
    if (context == null) return VaultAuthResult.unavailable;
    final ok = await showStaffPinDialog(context, reason);
    return ok ? VaultAuthResult.success : VaultAuthResult.denied;
  }
}
```

### `VaultAvailabilityCheck`

```dart
abstract interface class VaultAvailabilityCheck {
  Future<bool> canAuthenticate();
}
```

Also implement this on your authenticator to tell vault_fill whether the
check can run on this device. When a check is needed before filling and this
returns `false`, `promptToSave` saves nothing and returns
`authenticationUnavailable`. Authenticators without it are assumed to work.

### `LocalVaultAuthenticator`

```dart
const LocalVaultAuthenticator({bool biometricOnly = false})
```

The default. It uses the `local_auth` plugin to ask for a face or
fingerprint, and allows the device PIN or passcode instead unless
`biometricOnly` is `true`. It keeps the check alive if the app briefly goes
to the background. Overlapping calls share one system prompt. A blank reason
is replaced with the English default, because iOS refuses an empty one.

| What happens | Result |
|---|---|
| The user passes the check | `success` |
| The user cancels, fails, times out, or picks the fallback | `denied` |
| No screen lock, no biometrics, plugin missing, or any other error | `unavailable` |

`canAuthenticate()` returns whether the device has a screen lock or
biometrics (with `biometricOnly`, whether biometrics are enrolled), and
`false` on any error.

### `VaultAuthResult`

`success`, `denied` or `unavailable`.

## Storage

### `VaultStorageAdapter`

Implement this to keep logins somewhere else, such as Hive, SQLite or your
own server.

| Method | Contract |
|---|---|
| `Future<List<VaultCredential>> readAll()` | Every saved login, with passwords, in any order. |
| `Future<void> write(VaultCredential credential)` | Saves, replacing any entry with the same `id`. |
| `Future<void> delete(String id)` | Deletes the entry with this `id`, if any. |
| `Future<Set<String>> readBlockedDomains()` | The "Never" domains. |
| `Future<void> writeBlockedDomains(Set<String> domains)` | Replaces the "Never" domains. |
| `Future<void> clear()` | Deletes everything in this vault, including "Never" domains. |

### `VaultFineGrainedStorage`

```dart
abstract interface class VaultFineGrainedStorage implements VaultStorageAdapter {
  Future<List<VaultCredential>> readAllWithoutPasswords();
  Future<VaultCredential?> read(String id);
  Future<void> clearCredentials();
  Future<void> reset();
}
```

Implement this too when your storage can read one login at a time. vault_fill
then lists logins without any password and decrypts only the one being
filled. Without it, vault_fill falls back to `readAll` and removes the
passwords itself, `clearCredentials` deletes each login, and `reset` calls
`clear`. Existing adapters keep compiling and working.

### `SecureVaultStorage`

```dart
const SecureVaultStorage({
  String namespace = 'default',
  FlutterSecureStorage storage = SecureVaultStorage.defaultStorage,
})
```

The built-in encrypted storage, using `flutter_secure_storage`. It implements
`VaultFineGrainedStorage`.

| Key | What it holds |
|---|---|
| `vault_fill.<namespace>.index` | `{"v": 2, "items": [...]}`: every login **without** its password. |
| `vault_fill.<namespace>.cred.<sha256>` | `{"v": 2, "id": ..., "password": ...}`: one password. The key is a SHA-256 hash of the login's `id`, so key names never show a username or site. |
| `vault_fill.<namespace>.blocked` | `{"v": 2, "domains": [...]}`: the "Never" domains. |

- **Where data is kept.** On Android, values are encrypted with a key in the
  Android Keystore. On iOS, they go in the Keychain, readable only while the
  device is unlocked and never moved to another device.
- **Moving from 0.2.** Data saved by 0.2 in `vault_fill.<namespace>.credentials`
  is moved to this layout the first time the vault is used. Domains are
  normalized again, duplicates keep the most recently used login, and the
  old key is deleted only after the new keys are written.
- **No lost changes.** Changes run one at a time, across every instance, so
  two saves at once can't overwrite each other.
- **Crash safety.** A new login is added to the index before its password is
  written, and a deleted login's password goes before its index entry, so a
  crash never leaves a password that nothing points to.
- **Damage.** An index that can't be read or decrypted throws
  `VaultStorageException` with `isCorrupted` set; `reset()` recovers. A single
  damaged password is deleted with its login, `read` throws a
  `VaultStorageException` without `isCorrupted`, and the other logins stay. A
  damaged "Never" list reads as empty. Data written by a newer version of
  vault_fill is refused without being changed. Messages never quote stored
  data.
- **Your own options.** Pass `storage` to change the plugin settings.
- **`schemaVersion`** is `2`.

### `InMemoryVaultStorage`

```dart
InMemoryVaultStorage([Iterable<VaultCredential> initial = const []])
```

Storage that is lost when the app closes. Use it in tests, demos and
screenshots. It implements `VaultFineGrainedStorage`.

### `VaultStorageException`

```dart
const VaultStorageException(String message, {bool isCorrupted = false})
```

Thrown when stored data can't be read. `message` never contains a password.
`isCorrupted` is true when the vault's list of logins is damaged, for example
after Android restored encrypted data onto a phone without the key.

## Theme, style and text

### `VaultThemeMode`

| Value | Colors |
|---|---|
| `app` | Follows your app's theme, from `Theme.of(context)`. The default. |
| `dark` | Chrome's dark colors. |
| `light` | Chrome's light colors. |
| `system` | Follows the **phone's** setting, even when your app's theme differs. |

vault_fill reads its colors each time it draws, so when your app's theme
changes, through any state management, it follows. You don't need to keep
any theme state for it.

### `VaultFillTheme`

```dart
const VaultFillTheme({
  Key? key,
  VaultThemeMode? themeMode,
  VaultPalette? palette,
  VaultDropdownStyle? style,
  VaultFillStrings? strings,
  required Widget child,
})
```

Sets colors, list style and text for everything below it. Put it in
`MaterialApp.builder` so that every page, prompt and sheet uses it:

```dart
MaterialApp(
  builder: (context, child) => VaultFillTheme(
    palette: VaultPalette.fromColorScheme(Theme.of(context).colorScheme),
    strings: const VaultFillStrings(save: 'Speichern'),
    child: child!,
  ),
)
```

| Member | What it does |
|---|---|
| `static VaultFillTheme? maybeOf(BuildContext context)` | The nearest theme, or null. |
| `static VaultFillStrings stringsOf(BuildContext context)` | The nearest theme's strings, or English. |
| `static VaultPalette paletteOf(BuildContext context, {VaultPalette? palette, VaultThemeMode? themeMode})` | The colors to use. Order: `palette`, then `themeMode`, then the theme's `palette`, then the theme's `style.palette`, then the theme's `themeMode`, then `app`. |
| `static VaultDropdownStyle styleOf(BuildContext context, [VaultDropdownStyle? style])` | `style`, or the theme's, or the default. |
| `static Widget carry(BuildContext context, {required Widget child})` | Wraps `child` in a copy of the nearest theme, for content shown in a new route. |

Settings passed straight to a widget or method win over the theme. The save
prompt, the list's bottom sheet and the password manager keep the theme
found where they were opened, even though they appear on the root navigator.

### `VaultPalette`

```dart
const VaultPalette({
  required Brightness brightness,
  required Color surface,        // background
  required Color onSurface,      // main text
  required Color muted,          // secondary text and icons
  required Color divider,        // borders and lines
  required Color highlight,      // the row picked with the arrow keys
  required Color iconBackground, // behind the round globe icon
  required Color accent,         // buttons
  required Color onAccent,       // text on buttons
})
```

| Member | What it is |
|---|---|
| `VaultPalette.dark` | Chrome's dark colors (`#202124` background). |
| `VaultPalette.light` | Chrome's light colors (white background). |
| `factory VaultPalette.fromColorScheme(ColorScheme scheme)` | Your app's colors: `surfaceContainerHigh` background, `onSurface` and `onSurfaceVariant` text, `outlineVariant` lines, `surfaceContainerHighest` highlight and icon background, `primary` and `onPrimary` buttons. |
| `static VaultPalette resolve(BuildContext context, VaultThemeMode mode)` | `dark` or `light` for a mode. |
| `ThemeData toThemeData()` | A Material theme matching the palette, used inside the list, sheets and prompts. |
| `==` and `hashCode` | Compare by value. |

### `VaultDropdownStyle`

```dart
const VaultDropdownStyle({
  VaultPalette? palette,
  double borderRadius = 12,
  double elevation = 8,
  int maxVisibleItems = 4,
  double itemHeight = 72,
  double? width,
  double gap = 4,
  bool showCaret = true,
  bool showManageFooter = true,
  @Deprecated('Use VaultFillStrings.managePasswords') String? manageLabel,
  TextStyle? usernameStyle,
  TextStyle? domainStyle,
  TextStyle? passwordStyle,
  VaultItemBuilder? itemBuilder,
  Duration openDuration = const Duration(milliseconds: 180),
})
```

| Setting | What it does |
|---|---|
| `palette` | Custom colors. Overrides `themeMode`. |
| `borderRadius` | Corner roundness of the card. Must be 0 or more. |
| `elevation` | Shadow strength. Must be 0 or more. |
| `maxVisibleItems` | Rows shown before the list scrolls. Must be more than 0. |
| `itemHeight` | Height of one row. It grows with the user's text size setting. |
| `width` | The card width. When `null`, it matches the field. A set width is kept inside the screen edges. |
| `gap` | Space between the field and the card. |
| `showCaret` | Draws the small arrow pointing at the field. |
| `showManageFooter` | Shows the "Manage passwords..." row. |
| `manageLabel` | Deprecated. Still wins over `VaultFillStrings.managePasswords` when set. |
| `usernameStyle`, `domainStyle`, `passwordStyle` | Changes merged into the default text styles of each line. |
| `itemBuilder` | Replaces the whole row. See below. |
| `openDuration` | Length of the fade-and-grow opening animation. Skipped when the user has turned animations off. |

`==` and `hashCode` compare by value.

### `VaultItemBuilder`

```dart
typedef VaultItemBuilder = Widget Function(
  BuildContext context,
  VaultCredential credential, // password is empty
  bool highlighted,           // picked with the arrow keys
  VoidCallback onSelected,    // call this to fill the login
);
```

```dart
style: VaultDropdownStyle(
  itemBuilder: (context, login, highlighted, onSelected) => ListTile(
    selected: highlighted,
    leading: const Icon(Icons.person),
    title: Text(login.displayName ?? login.username),
    onTap: onSelected,
  ),
),
```

### `VaultFillStrings`

```dart
const VaultFillStrings({ ...every string below, all optional })
```

Every piece of text vault_fill shows. Any you leave out stays in English.

| Field | English default |
|---|---|
| `savePasswordTitle` | Save password? |
| `updatePasswordTitle` | Update password? |
| `save` | Save |
| `update` | Update |
| `never` | Never |
| `close` | Close |
| `useSavedPassword` | Use a saved password? |
| `managePasswords` | Manage passwords... |
| `savedPasswords` | Saved passwords |
| `noSavedPasswords` | No saved passwords yet |
| `loading` | Loading... |
| `neverSaved` | Never saved |
| `deleteConfirmation` | Delete this password? |
| `delete` | Delete |
| `cancel` | Cancel |
| `showPassword` | Show password |
| `hidePassword` | Hide password |
| `passwordHidden` | Password hidden (for screen readers) |
| `authenticationUnavailable` | Screen lock or biometrics are not set up on this device. |
| `passwordNotShown` | The password could not be shown. |
| `somethingWentWrong` | Something went wrong. Please try again. |
| `authenticationReason` | Verify it's you to use this password |
| `copied(username)` | Copied {username} |
| `deleted(username)` | Deleted {username} |
| `copyUsername(username)` | Copy {username} |
| `deleteLogin(username)` | Delete {username} |
| `allowSaving(domain)` | Allow saving for {domain} |
| `fillLogin(username, domain)` | Fill in {username} for {domain} (for screen readers) |

## Enums

| Enum | Values |
|---|---|
| `StorageMode` | `encrypted`, `biometricProtected`, `custom` |
| `VaultDisplayMode` | `overlay` (card under the field), `bottomSheet`, `adaptive` (sheet below `compactBreakpoint`, card above) |
| `VaultSavePrompt` | `banner` (card at the top, closes by itself), `bottomSheet`, `dialog`, `silent` (save without asking, unless "Never") |
| `VaultSaveResult` | `saved`, `unchanged`, `never`, `dismissed`, `authenticationUnavailable` |
| `VaultOnCorrupted` | `throwError`, `resetSilently` |
| `VaultFieldType` | `username`, `password` |
| `VaultThemeMode` | `app`, `dark`, `light`, `system` |
| `VaultAuthResult` | `success`, `denied`, `unavailable` |

## Testing helpers

`package:vault_fill/testing.dart` exports:

- `FakeVaultAuthenticator(VaultAuthResult result, {bool canAuthenticate = true})`:
  answers every check with `result` and records each `reasons` entry. Change
  `result` or `available` during a test. `calls` counts checks.
- `InMemoryVaultStorage`, also exported by the main library.

```dart
final auth = FakeVaultAuthenticator(VaultAuthResult.denied);
final vault = VaultFillController(
  security: VaultSecurityConfig.biometricProtected(authenticator: auth),
  storage: InMemoryVaultStorage(),
);
await vault.ensureLoaded();
```

Tips:

- Pass the controller to your widgets instead of using `VaultFill.controller`.
- Leave `clearOnReinstall` off in widget tests; it waits for the native
  plugin, which doesn't answer in tests.

## Behavior you get without writing code

- **One login per account.** Saving the same domain and username again
  updates it instead of adding a copy. Letter case and spaces in the username
  don't matter.
- **Many accounts.** Every saved username for a domain appears in the list,
  most recently used first.
- **Changed passwords.** When the password differs from the saved one, the
  prompt reads "Update password?" instead of "Save password?".
- **No repeat prompts.** An unchanged login is never asked about again, and a
  "Never" domain is never asked about until the user allows it again.
- **Passwords stay out of memory.** The cached list of logins never holds
  passwords. A password is decrypted only for the single login being filled
  or revealed, after any required check.
- **Safe logging.** `toString`, `toJson`, errors, asserts and screen-reader
  labels never include a password.
- **Only one banner.** A new save banner replaces any banner still showing,
  and the old one's timer stops.
- **Accessibility.** The opening animation is skipped when the user has
  turned animations off, rows grow with the text size setting, and hidden
  passwords are announced as hidden.
- **Works with your theme toggle.** Colors follow your app's theme without
  any state management.

## Errors

| Where | What you get |
|---|---|
| `save`, `promptToSave` or `block` with an empty domain, username or password | `ArgumentError` (the password is never included) |
| `VaultFillGroup` with a domain that normalizes to nothing | An assert in debug mode |
| `VaultFill.controller` before `initialize` | `StateError` in debug mode; a one-time report in release |
| Any controller method after `dispose` | `StateError` |
| `search` before the logins load | An assert in debug mode |
| A field that uses neither of the group's controllers | An assert in debug mode |
| Storage index can't be read | `VaultStorageException` with `isCorrupted` |
| One saved password can't be read | That login is removed; `VaultStorageException` reaches `onError` |
| A storage error while the list is in use | `onError` on the group, or `FlutterError.reportError` |
| The check fails while filling | `fill` returns `false` and `onAuthenticationFailed` is called |
| The check fails in the manager | A message in the sheet; the password stays hidden |
| `VaultFillField` without a group above it | `FlutterError` saying to add a `VaultFillGroup` |

## Limits

- **No access to the phone's own passwords.** vault_fill can't read
  passwords saved by Apple Passwords, iCloud Keychain or Google Password
  Manager, and it can't save to them. You can offer both: give your fields
  `autofillHints` inside an `AutofillGroup`, and the phone also suggests its
  own logins. The iOS QuickType bar or the Android autofill popup can then
  show at the same time as vault_fill's list. For vault_fill alone, set
  `autofillHints: null` on your fields.
- **The check isn't extra encryption.** The face, fingerprint or PIN check is
  run by the app. Someone with full control of the device may get around it.
- **The check proves who can unlock the phone, not who is holding it.** On a
  shared device, everyone who knows the device PIN passes it. Use a
  namespace per store, call `forget` or `clear` at sign-out, or plug in your
  own `VaultAuthenticator`.
- **Filled passwords are plain text in your controller.** After a fill, the
  password sits in your `TextEditingController` like any typed password.
- **Screenshots on iOS.** iOS lets apps know about a screenshot only after
  it is taken. vault_fill hides shown passwords right after, but the
  screenshot may already contain one.
- **Android backups.** Restoring encrypted data onto a new phone makes it
  unreadable. Exclude the secure storage from backup (see the README) or use
  `onCorrupted`.
- **One isolate.** Controllers share changes inside one isolate only.
- **Apps must use `material_ui`.** vault_fill is built on
  `package:material_ui`. Under a `MaterialApp` from
  `package:flutter/material.dart`, the manager and prompts can't find their
  localizations and `VaultThemeMode.app` can't see your theme. In debug mode,
  `VaultFillGroup` fails an assert saying so.
- **Android and iOS only.** On other platforms the built-in storage keeps
  logins in memory, the native screen protection does nothing, and
  everything else works.
