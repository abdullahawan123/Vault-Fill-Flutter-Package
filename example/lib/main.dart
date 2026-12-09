import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_fill/vault_fill.dart';

import 'vault_dial.dart';

void main() => runApp(const DemoApp());

/// The demo app.
class DemoApp extends StatefulWidget {
  /// Creates the app. Tests can pass their own [storage].
  const DemoApp({super.key, this.storage});

  /// Where logins are kept. Defaults to encrypted storage.
  final VaultStorageAdapter? storage;

  @override
  State<DemoApp> createState() => _DemoAppState();
}

class _DemoAppState extends State<DemoApp> {
  VaultThemeMode _theme = VaultThemeMode.dark;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'vault_fill demo',
    debugShowCheckedModeBanner: false,
    theme: _appTheme(Brightness.light),
    darkTheme: _appTheme(Brightness.dark),
    themeMode: switch (_theme) {
      VaultThemeMode.dark => ThemeMode.dark,
      VaultThemeMode.light => ThemeMode.light,
      VaultThemeMode.system || VaultThemeMode.app => ThemeMode.system,
    },
    home: LoginPage(
      storage: widget.storage,
      theme: _theme,
      onThemeChanged: (value) => setState(() => _theme = value),
    ),
  );
}

ThemeData _appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final ink = dark ? const Color(0xFFEAF3EF) : spruce;
  final page = dark ? spruce : const Color(0xFFD3E4DD);
  final field = dark ? const Color(0xFF1B504D) : const Color(0xFFF4FAF7);
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );
  return ThemeData(
    brightness: brightness,
    fontFamily: 'Bricolage',
    scaffoldBackgroundColor: page,
    colorScheme: ColorScheme.fromSeed(
      seedColor: spruce,
      brightness: brightness,
      primary: dark ? brass : spruce,
      onPrimary: dark ? spruce : Colors.white,
      surface: page,
      onSurface: ink,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: field,
      contentPadding: const EdgeInsets.all(18),
      border: border(Colors.transparent, 0),
      enabledBorder: border(Colors.transparent, 0),
      focusedBorder: border(dark ? brass : spruce, 2),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// A login form with switches for the package's main options.
class LoginPage extends StatefulWidget {
  /// Creates the page.
  const LoginPage({
    super.key,
    required this.theme,
    required this.onThemeChanged,
    this.storage,
  });

  /// The chosen dropdown theme.
  final VaultThemeMode theme;

  /// Called when another theme is chosen.
  final ValueChanged<VaultThemeMode> onThemeChanged;

  /// Where logins are kept. Defaults to encrypted storage.
  final VaultStorageAdapter? storage;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const _domain = 'demo.example.com';

  // This macOS setting lets the demo run without a developer certificate.
  static const _secureStorage = SecureVaultStorage(
    storage: FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
      ),
      mOptions: MacOsOptions(usesDataProtectionKeychain: false),
    ),
  );

  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late VaultFillController _vault = _createVault(biometric: false);

  VaultDisplayMode _display = VaultDisplayMode.overlay;
  VaultSavePrompt _prompt = VaultSavePrompt.banner;
  bool _biometric = false;
  double _dialTurns = 0;

  VaultFillController _createVault({required bool biometric}) =>
      VaultFillController(
        security: biometric
            ? const VaultSecurityConfig.biometricProtected()
            : const VaultSecurityConfig.encrypted(),
        storage: widget.storage ?? _secureStorage,
      );

  void _setBiometric(bool value) {
    final old = _vault;
    setState(() {
      _biometric = value;
      _vault = _createVault(biometric: value);
    });
    // Widgets still listen to the old vault until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _vault.dispose();
    super.dispose();
  }

  void _turnDial() => setState(() => _dialTurns += 0.4);

  Future<void> _signIn() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await _guard(() async {
      final result = await VaultFill.promptToSave(
        context,
        domain: _domain,
        username: _email.text,
        password: _password.text,
        prompt: _prompt,
        controller: _vault,
      );
      if (!mounted) return;
      _turnDial();
      _say(switch (result) {
        VaultSaveResult.saved => 'Password saved',
        VaultSaveResult.unchanged => 'Signed in',
        VaultSaveResult.never => 'Signed in. This site is never saved.',
        VaultSaveResult.dismissed => 'Signed in without saving',
        VaultSaveResult.authenticationUnavailable =>
          'Signed in. Set up a screen lock to save passwords.',
      });
    });
  }

  Future<void> _addSamples() => _guard(() async {
    for (final name in ['ada', 'grace', 'alan']) {
      await _vault.save(
        domain: _domain,
        username: '$name@example.com',
        password: 'sample-$name-password',
      );
    }
    _say('Added 3 sample logins');
  });

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      _say('Storage error: $error');
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openOptions() {
    FocusScope.of(context).unfocus();
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => StatefulBuilder(
          builder: (context, refresh) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            child: _buildOptions(context, (change) {
              change();
              refresh(() {});
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final dial = width.clamp(0, 460) * 0.98;
    return Scaffold(
      body: Stack(
        children: [
          // The dial hangs off the top corner, like the front of a safe.
          PositionedDirectional(
            top: -dial * 0.36,
            end: -dial * 0.3,
            child: VaultDial(turns: _dialTurns, size: dial),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: IconButton.filledTonal(
                          tooltip: 'Options',
                          onPressed: _openOptions,
                          icon: const Icon(Icons.tune),
                        ),
                      ),
                      SizedBox(height: dial * 0.4),
                      _buildForm(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() => VaultFillGroup(
    domain: _domain,
    controller: _vault,
    usernameController: _email,
    passwordController: _password,
    displayMode: _display,
    onAutofillComplete: (_) => _turnDial(),
    onAuthenticationFailed: (result) => _say(
      result == VaultAuthResult.unavailable
          ? 'Set up a screen lock on this phone first'
          : 'Not verified, so nothing was filled in',
    ),
    onError: (error, stackTrace) => _say('Storage error: $error'),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Open your\naccount',
            style: TextStyle(
              fontSize: 46,
              height: 0.98,
              letterSpacing: -1.4,
              color: Theme.of(context).colorScheme.onSurface,
              fontVariations: const [
                FontVariation('wght', 750),
                FontVariation('opsz', 48),
              ],
            ),
          ),
          const SizedBox(height: 28),
          VaultFillField(
            child: TextFormField(
              key: const Key('email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: (text) =>
                  text!.trim().isEmpty ? 'Enter your email' : null,
            ),
          ),
          const SizedBox(height: 14),
          VaultFillField(
            type: VaultFieldType.password,
            child: TextFormField(
              key: const Key('password'),
              controller: _password,
              obscureText: true,
              onFieldSubmitted: (_) => _signIn(),
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (text) => text!.isEmpty ? 'Enter a password' : null,
            ),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _signIn,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontFamily: 'Bricolage',
                fontSize: 18,
                fontVariations: [FontVariation('wght', 700)],
              ),
            ),
            child: const Text('Sign in'),
          ),
        ],
      ),
    ),
  );

  Widget _buildOptions(
    BuildContext sheet,
    void Function(VoidCallback) update,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Options', style: Theme.of(sheet).textTheme.headlineSmall),
      _choice(
        'Theme',
        const {
          VaultThemeMode.dark: 'Dark',
          VaultThemeMode.light: 'Light',
          VaultThemeMode.system: 'Same as phone',
        },
        widget.theme,
        (value) => update(() => widget.onThemeChanged(value)),
      ),
      _choice(
        'Show logins in',
        const {
          VaultDisplayMode.overlay: 'Floating card',
          VaultDisplayMode.bottomSheet: 'Bottom sheet',
          VaultDisplayMode.adaptive: 'Best for screen',
        },
        _display,
        (value) => update(() => setState(() => _display = value)),
      ),
      _choice(
        'Ask to save with',
        const {
          VaultSavePrompt.banner: 'Banner',
          VaultSavePrompt.bottomSheet: 'Sheet',
          VaultSavePrompt.dialog: 'Dialog',
          VaultSavePrompt.silent: 'No question',
        },
        _prompt,
        (value) => update(() => setState(() => _prompt = value)),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Biometric lock'),
        subtitle: const Text('Ask for a face, fingerprint or PIN first'),
        value: _biometric,
        onChanged: (value) => update(() => _setBiometric(value)),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: () {
              Navigator.pop(sheet);
              unawaited(_addSamples());
            },
            child: const Text('Add sample logins'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(sheet);
              unawaited(
                VaultFill.showManager(
                  context,
                            controller: _vault,
                ),
              );
            },
            child: const Text('Manage passwords'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(sheet);
              unawaited(
                _guard(() async {
                  await _vault.clear();
                  _say('Deleted all saved logins');
                }),
              );
            },
            child: const Text('Delete all logins'),
          ),
        ],
      ),
    ],
  );

  Widget _choice<T>(
    String label,
    Map<T, String> choices,
    T selected,
    ValueChanged<T> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(:key, :value) in choices.entries)
              ChoiceChip(
                label: Text(value),
                selected: key == selected,
                onSelected: (_) => onChanged(key),
              ),
          ],
        ),
      ],
    ),
  );
}
