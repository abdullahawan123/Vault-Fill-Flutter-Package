import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_fill/testing.dart';
import 'package:vault_fill/vault_fill.dart';

Future<bool> showStaffPinDialog(BuildContext context, String reason) async =>
    true;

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

class _Snippets {
  final email = TextEditingController();
  final password = TextEditingController();
  final Widget loginForm = const SizedBox();

  void signIn() {}
  void showSavedMessage() {}

  Future<void> initializeCalls() async {
    await VaultFill.initialize();
    await VaultFill.initialize(
      security: const VaultSecurityConfig.biometricProtected(),
    );
    await VaultFill.initialize(
      security: const VaultSecurityConfig.encrypted(namespace: 'store-42'),
    );
    try {
      await VaultFill.initialize();
    } on VaultStorageException catch (error) {
      if (!error.isCorrupted) rethrow;
      await VaultFill.resetCorruptedVault();
    }
    await VaultFill.initialize(onCorrupted: VaultOnCorrupted.resetSilently);
    await VaultFill.initialize(clearOnReinstall: true);
    await VaultFill.initialize(
      security: const VaultSecurityConfig.biometricProtected(
        authenticator: LocalVaultAuthenticator(biometricOnly: true),
      ),
    );
  }

  Future<void> contextCalls(BuildContext context) async {
    await VaultFill.promptToSave(
      context,
      domain: 'example.com',
      username: email.text,
      password: password.text,
    );
    final result = await VaultFill.promptToSave(
      context,
      domain: 'example.com',
      username: email.text,
      password: password.text,
      prompt: VaultSavePrompt.banner,
    );
    if (result == VaultSaveResult.saved) {
      showSavedMessage();
    }
    unawaited(
      VaultFill.promptToSave(
        context,
        domain: 'myapp.com',
        username: email.text,
        password: password.text,
        prompt: VaultSavePrompt.bottomSheet,
      ),
    );
    await VaultFill.showManager(context);
  }

  Future<void> vaultCalls() async {
    await VaultFill.save(
      domain: 'example.com',
      username: email.text,
      password: password.text,
    );
    await VaultFill.clear();
    await VaultFill.clear(keepNeverChoices: true);
    await VaultFill.forget(domain: 'example.com', username: email.text);
  }

  List<Widget> widgets(BuildContext context) => [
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
    ),
    VaultFillGroup(
      domain: 'example.com',
      usernameController: email,
      passwordController: password,
      themeMode: VaultThemeMode.light,
      displayMode: VaultDisplayMode.bottomSheet,
      style: VaultDropdownStyle(
        itemBuilder: (context, login, highlighted, onSelected) => ListTile(
          selected: highlighted,
          leading: const Icon(Icons.person),
          title: Text(login.displayName ?? login.username),
          onTap: onSelected,
        ),
      ),
      child: loginForm,
    ),
    TextButton(
      onPressed: () => VaultFill.showManager(context),
      child: const Text('Manage passwords'),
    ),
    ListenableBuilder(
      listenable: VaultFill.controller,
      builder: (context, _) =>
          Text('${VaultFill.controller.credentials.length} saved'),
    ),
  ];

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

  Widget app() => MaterialApp(
    builder: (context, child) => VaultFillTheme(
      palette: VaultPalette.fromColorScheme(Theme.of(context).colorScheme),
      strings: const VaultFillStrings(
        savePasswordTitle: 'Passwort speichern?',
        save: 'Speichern',
        never: 'Nie',
      ),
      child: child!,
    ),
    home: const SizedBox(),
  );
}

void main() {
  test('doc snippets compile and build their objects', () async {
    final snippets = _Snippets();
    expect(snippets.app(), isA<MaterialApp>());
    expect(
      const StaffPinAuthenticator(GlobalObjectKey<NavigatorState>('nav'))
          .authenticate('reason'),
      completion(VaultAuthResult.unavailable),
    );

    final auth = FakeVaultAuthenticator(VaultAuthResult.denied);
    final vault = VaultFillController(
      security: VaultSecurityConfig.biometricProtected(authenticator: auth),
      storage: InMemoryVaultStorage(),
    );
    await vault.ensureLoaded();
    expect(vault.isLoaded, isTrue);
    vault.dispose();
  });

  testWidgets('custom picker snippet fills from the list', (tester) async {
    final snippets = _Snippets();
    final vault = VaultFillController(storage: InMemoryVaultStorage());
    addTearDown(vault.dispose);
    await vault.save(domain: 'myapp.com', username: 'ann', password: 'pw');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VaultFillGroup(
            controller: vault,
            domain: 'myapp.com',
            usernameController: snippets.email,
            passwordController: snippets.password,
            child: Builder(builder: snippets.accountButtons),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ann'));
    await tester.pumpAndSettle();
    expect(snippets.email.text, 'ann');
    expect(snippets.password.text, 'pw');
  });

  testWidgets('a group outside a material_ui app fails an assert', (
    tester,
  ) async {
    final vault = VaultFillController(storage: InMemoryVaultStorage());
    addTearDown(vault.dispose);
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('en'),
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: VaultFillGroup(
            controller: vault,
            domain: 'x.com',
            usernameController: TextEditingController(),
            passwordController: TextEditingController(),
            child: const SizedBox(),
          ),
        ),
      ),
    );
    final error = tester.takeException();
    expect(error, isA<AssertionError>());
    expect('$error', contains('package:material_ui'));
  });
}
