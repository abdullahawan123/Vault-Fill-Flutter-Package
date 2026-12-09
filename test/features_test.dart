import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_fill/src/platform/vault_platform.dart';
import 'package:vault_fill/src/shared_vault.dart';
import 'package:vault_fill/src/widgets/chrome_dropdown_overlay.dart';
import 'package:vault_fill/src/widgets/vault_save_banner.dart';
import 'package:vault_fill/testing.dart';
import 'package:vault_fill/vault_fill.dart';

import 'support.dart';

const channel = MethodChannel('vault_fill');

class DeletingAuthenticator implements VaultAuthenticator {
  DeletingAuthenticator(this.storage);

  final VaultStorageAdapter storage;

  @override
  Future<VaultAuthResult> authenticate(String reason) async {
    for (final item in await storage.readAll()) {
      await storage.delete(item.id);
    }
    return VaultAuthResult.success;
  }
}

class SlowAuthenticator implements VaultAuthenticator {
  final Completer<VaultAuthResult> gate = Completer();
  int calls = 0;

  @override
  Future<VaultAuthResult> authenticate(String reason) {
    calls++;
    return gate.future;
  }
}

class ThrowingAuthenticator implements VaultAuthenticator {
  @override
  Future<VaultAuthResult> authenticate(String reason) =>
      Future.error(PlatformException(code: 'weird'));
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    VaultPlatform.resetForTest();
  });

  tearDown(() {
    final shared = sharedVault.value;
    sharedVault.value = null;
    shared?.dispose();
  });

  VaultFillController makeVault(
    List<String> users, {
    VaultSecurityConfig security = const VaultSecurityConfig.encrypted(),
    VaultStorageAdapter? storage,
  }) {
    final vault = VaultFillController(
      security: security,
      storage: storage ?? InMemoryVaultStorage(users.map(cred)),
    );
    addTearDown(vault.dispose);
    return vault;
  }

  HarnessState stateOf(WidgetTester tester) =>
      tester.state<HarnessState>(find.byType(Harness));

  Future<void> tapUser(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.tap(userField);
    await tester.pumpAndSettle();
  }

  Future<VaultSaveResult> ask(
    WidgetTester tester,
    VaultFillController vault, {
    VaultSavePrompt prompt = VaultSavePrompt.banner,
    bool ignoreNever = false,
    String domain = 'example.com',
  }) => VaultFill.promptToSave(
    tester.element(userField),
    domain: domain,
    username: 'new@x.com',
    password: 'secret',
    prompt: prompt,
    ignoreNever: ignoreNever,
    controller: vault,
  );

  group('shared controller', () {
    test('reading it before initialize throws in debug mode', () {
      expect(() => VaultFill.controller, throwsStateError);
      expect(VaultFill.isInitialized, isFalse);
    });

    test('initialize twice with the same settings keeps one vault', () async {
      await VaultFill.initialize();
      final first = VaultFill.controller;
      await VaultFill.initialize(
        security: const VaultSecurityConfig.encrypted(namespace: 'default'),
      );
      expect(identical(VaultFill.controller, first), isTrue);
      expect(first.isDisposed, isFalse);
    });

    test('initialize with new settings replaces and disposes', () async {
      await VaultFill.initialize();
      final first = VaultFill.controller;
      await VaultFill.initialize(
        security: const VaultSecurityConfig.encrypted(namespace: 'two'),
      );
      expect(first.isDisposed, isTrue);
      expect(VaultFill.controller.security.namespace, 'two');
    });

    testWidgets('a mounted group switches to stricter settings', (
      tester,
    ) async {
      final adapter = InMemoryVaultStorage([cred('ann@x.com')]);
      await VaultFill.initialize(
        security: VaultSecurityConfig.custom(adapter: adapter),
      );
      VaultAuthResult? failure;
      await tester.pumpWidget(Harness(onAuthFailed: (r) => failure = r));
      await tapUser(tester);
      await tester.tap(find.text('ann@x.com'));
      await tester.pumpAndSettle();
      expect(stateOf(tester).pass.text, 'pw-ann@x.com');

      final auth = FakeVaultAuthenticator(VaultAuthResult.denied);
      await VaultFill.initialize(
        security: VaultSecurityConfig.custom(
          adapter: adapter,
          authenticateOnFill: true,
          authenticator: auth,
        ),
      );
      await tester.pumpAndSettle();
      stateOf(tester).pass.clear();
      stateOf(tester).user.clear();
      await tester.tap(userField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ann@x.com'));
      await tester.pumpAndSettle();
      expect(auth.calls, 1);
      expect(failure, VaultAuthResult.denied);
      expect(stateOf(tester).pass.text, isEmpty);
    });

    test('corrupted data throws by default and can be reset', () async {
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.index': 'garbage',
      });
      await expectLater(
        VaultFill.initialize(),
        throwsA(
          isA<VaultStorageException>().having(
            (e) => e.isCorrupted,
            'isCorrupted',
            isTrue,
          ),
        ),
      );
      await VaultFill.resetCorruptedVault();
      expect(VaultFill.controller.isLoaded, isTrue);
    });

    test('corrupted data can be reset silently', () async {
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.index': 'garbage',
      });
      await VaultFill.initialize(onCorrupted: VaultOnCorrupted.resetSilently);
      expect(VaultFill.controller.credentials, isEmpty);
      expect(VaultFill.controller.isLoaded, isTrue);
    });
  });

  group('clearOnReinstall', () {
    Map<String, bool> markers = {};

    setUp(() {
      markers = {};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final name = call.arguments as String;
            return switch (call.method) {
              'hasInstallMarker' => markers[name] ?? false,
              'setInstallMarker' => markers[name] = true,
              _ => null,
            };
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    test('clears logins left from an earlier install, once', () async {
      await VaultFill.initialize();
      await VaultFill.save(domain: 'a.com', username: 'u', password: 'p');
      sharedVault.value?.dispose();
      sharedVault.value = null;

      await VaultFill.initialize(clearOnReinstall: true);
      expect(VaultFill.controller.credentials, isEmpty);
      expect(markers.values, [true]);

      await VaultFill.save(domain: 'a.com', username: 'u', password: 'p');
      sharedVault.value?.dispose();
      sharedVault.value = null;
      await VaultFill.initialize(clearOnReinstall: true);
      expect(VaultFill.controller.credentials, hasLength(1));
    });

    test('does nothing without the plugin', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) => throw MissingPluginException(),
          );
      await VaultFill.initialize();
      await VaultFill.save(domain: 'a.com', username: 'u', password: 'p');
      sharedVault.value?.dispose();
      sharedVault.value = null;
      await VaultFill.initialize(clearOnReinstall: true);
      expect(VaultFill.controller.credentials, hasLength(1));
    });
  });

  group('promptToSave', () {
    for (final prompt in [
      VaultSavePrompt.banner,
      VaultSavePrompt.bottomSheet,
      VaultSavePrompt.dialog,
    ]) {
      testWidgets('${prompt.name} works after leaving the login page', (
        tester,
      ) async {
        final vault = makeVault([]);
        await tester.pumpWidget(Harness(vault: vault));
        final result = ask(tester, vault, prompt: prompt);
        Navigator.of(tester.element(userField)).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const Text('home')),
        );
        await tester.pumpAndSettle();
        expect(find.text('home'), findsOneWidget);
        expect(find.text('Save password?'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(await result, VaultSaveResult.saved);
        expect(vault.credentials, [
          VaultCredential(
            domain: 'example.com',
            username: 'new@x.com',
            password: '',
          ),
        ]);
      });
    }

    testWidgets('silent respects "Never" unless told otherwise', (
      tester,
    ) async {
      final vault = makeVault([]);
      await tester.pumpWidget(Harness(vault: vault));
      await vault.block('example.com');
      expect(
        await ask(tester, vault, prompt: VaultSavePrompt.silent),
        VaultSaveResult.never,
      );
      expect(vault.credentials, isEmpty);
      expect(
        await ask(
          tester,
          vault,
          prompt: VaultSavePrompt.silent,
          ignoreNever: true,
        ),
        VaultSaveResult.saved,
      );
      expect(vault.credentials, hasLength(1));
    });

    testWidgets('ignoreNever shows the prompt on a blocked site', (
      tester,
    ) async {
      final vault = makeVault([]);
      await tester.pumpWidget(Harness(vault: vault));
      await vault.block('example.com');
      final result = ask(tester, vault, ignoreNever: true);
      await tester.pumpAndSettle();
      expect(find.text('Save password?'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await result, VaultSaveResult.saved);
    });

    testWidgets('saves nothing when the needed check cannot run', (
      tester,
    ) async {
      final vault = makeVault(
        [],
        security: VaultSecurityConfig.biometricProtected(
          authenticator: FakeVaultAuthenticator(
            VaultAuthResult.success,
            canAuthenticate: false,
          ),
        ),
      );
      await tester.pumpWidget(Harness(vault: vault));
      for (final prompt in VaultSavePrompt.values) {
        final result = ask(tester, vault, prompt: prompt);
        await tester.pumpAndSettle();
        expect(find.text('Save password?'), findsNothing);
        expect(await result, VaultSaveResult.authenticationUnavailable);
      }
      expect(vault.credentials, isEmpty);
    });

    testWidgets('bad input is refused before anything is shown', (
      tester,
    ) async {
      final vault = makeVault([]);
      await tester.pumpWidget(Harness(vault: vault));
      for (final domain in ['', '   ', 'https://']) {
        expect(() => ask(tester, vault, domain: domain), throwsArgumentError);
      }
      expect(
        () => VaultFill.promptToSave(
          tester.element(userField),
          domain: 'example.com',
          username: 'a',
          password: '',
          controller: vault,
        ),
        throwsA(isA<ArgumentError>().having((e) => '$e', 'text', isNot(''))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Save password?'), findsNothing);
    });

    testWidgets('a group with an empty domain fails in debug mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: VaultFillGroup(
            domain: 'https://',
            controller: makeVault([]),
            usernameController: TextEditingController(),
            passwordController: TextEditingController(),
            child: const SizedBox(),
          ),
        ),
      );
      expect(tester.takeException(), isAssertionError);
    });
  });

  group('theme', () {
    VaultPalette shownPalette(WidgetTester tester) =>
        tester.widget<ChromeDropdownCard>(card).palette;

    testWidgets('follows the app theme by default', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(
        Harness(
          vault: makeVault(['a']),
          appTheme: ThemeData(brightness: Brightness.dark),
        ),
      );
      await tapUser(tester);
      expect(shownPalette(tester), VaultPalette.dark);

      await tester.pumpWidget(
        Harness(
          vault: makeVault(['a']),
          appTheme: ThemeData(brightness: Brightness.light),
        ),
      );
      await tester.pumpAndSettle();
      expect(shownPalette(tester), VaultPalette.light);
    });

    testWidgets('a VaultFillTheme sets palette and strings once', (
      tester,
    ) async {
      final scheme = ColorScheme.fromSeed(seedColor: Colors.purple);
      await tester.pumpWidget(
        Harness(
          vault: makeVault(['a']),
          wrap: (child) => VaultFillTheme(
            palette: VaultPalette.fromColorScheme(scheme),
            strings: const VaultFillStrings(managePasswords: 'Gérer'),
            child: child,
          ),
        ),
      );
      await tapUser(tester);
      expect(shownPalette(tester).accent, scheme.primary);
      expect(shownPalette(tester).surface, scheme.surfaceContainerHigh);
      expect(find.text('Gérer'), findsOneWidget);
    });

    testWidgets('settings on the group win over the theme', (tester) async {
      await tester.pumpWidget(
        Harness(
          vault: makeVault(['a']),
          themeMode: VaultThemeMode.light,
          wrap: (child) =>
              VaultFillTheme(themeMode: VaultThemeMode.dark, child: child),
        ),
      );
      await tapUser(tester);
      expect(shownPalette(tester), VaultPalette.light);
    });

    testWidgets('the old manageLabel still works', (tester) async {
      await tester.pumpWidget(
        Harness(
          vault: makeVault(['a']),
          style: const VaultDropdownStyle(manageLabel: 'Old label'),
        ),
      );
      await tapUser(tester);
      expect(find.text('Old label'), findsOneWidget);
    });

    test('fromColorScheme maps the documented colors', () {
      final scheme = ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: Brightness.dark,
      );
      final palette = VaultPalette.fromColorScheme(scheme);
      expect(palette.brightness, Brightness.dark);
      expect(palette.onSurface, scheme.onSurface);
      expect(palette.muted, scheme.onSurfaceVariant);
      expect(palette.divider, scheme.outlineVariant);
      expect(palette.highlight, scheme.surfaceContainerHighest);
      expect(palette.onAccent, scheme.onPrimary);
      expect(palette, VaultPalette.fromColorScheme(scheme));
    });
  });

  group('translations', () {
    const german = VaultFillStrings(
      savePasswordTitle: 'Passwort speichern?',
      save: 'Speichern',
      never: 'Nie',
      close: 'Schließen',
      useSavedPassword: 'Gespeichertes Passwort?',
      savedPasswords: 'Passwörter',
      showPassword: 'Anzeigen',
      authenticationReason: 'Bitte bestätigen',
    );

    Widget german0(Widget child) =>
        VaultFillTheme(strings: german, child: child);

    testWidgets('the save prompt and its routes use them', (tester) async {
      final vault = makeVault([]);
      await tester.pumpWidget(Harness(vault: vault, wrap: german0));
      for (final prompt in [
        VaultSavePrompt.banner,
        VaultSavePrompt.bottomSheet,
        VaultSavePrompt.dialog,
      ]) {
        final result = ask(tester, vault, prompt: prompt);
        await tester.pumpAndSettle();
        expect(find.text('Passwort speichern?'), findsOneWidget);
        expect(find.text('Nie'), findsOneWidget);
        expect(find.byTooltip('Schließen'), findsOneWidget);
        await tester.tap(find.byTooltip('Schließen'));
        await tester.pumpAndSettle();
        expect(await result, VaultSaveResult.dismissed);
      }
    });

    testWidgets('the sheet, manager and check use them', (tester) async {
      final auth = FakeVaultAuthenticator(VaultAuthResult.success);
      final vault = makeVault([
        'a',
      ], security: VaultSecurityConfig.biometricProtected(authenticator: auth));
      await tester.pumpWidget(
        Harness(
          vault: vault,
          wrap: german0,
          mode: VaultDisplayMode.bottomSheet,
        ),
      );
      await tapUser(tester);
      expect(find.text('Gespeichertes Passwort?'), findsOneWidget);
      await tester.tap(find.text('Manage passwords...'));
      await tester.pumpAndSettle();
      expect(find.text('Passwörter'), findsOneWidget);
      await tester.tap(find.byTooltip('Anzeigen'));
      await tester.pumpAndSettle();
      expect(auth.reasons, ['Bitte bestätigen']);
    });
  });

  group('right-to-left', () {
    testWidgets('the card, caret and banner mirror', (tester) async {
      final vault = makeVault(['a']);
      await tester.pumpWidget(
        Harness(vault: vault, direction: TextDirection.rtl),
      );
      await tapUser(tester);
      expect(tester.getTopLeft(card).dx, tester.getTopLeft(userField).dx);
      final shape = tester
          .widget<Material>(
            find.descendant(of: card, matching: find.byType(Material)).first,
          )
          .shape!;
      final rect = tester.getRect(card);
      final path = shape.getOuterPath(Offset.zero & rect.size);
      expect(path.contains(Offset(rect.width - 30, 2)), isTrue);
      expect(path.contains(const Offset(30, 2)), isFalse);

      await tester.tapAt(const Offset(400, 590));
      await tester.pumpAndSettle();
      final result = ask(tester, vault);
      await tester.pumpAndSettle();
      final banner = tester.getRect(find.byType(VaultSaveCard));
      expect(banner.left, lessThan(400 - banner.width / 2));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await result;
    });
  });

  group('field type', () {
    testWidgets('is worked out from the controller', (tester) async {
      await tester.pumpWidget(
        Harness(vault: makeVault(['ann@x.com']), passwordType: null),
      );
      await tester.pumpAndSettle();
      await tester.tap(passField);
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      await tester.enterText(passField, 'typed');
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(stateOf(tester).pass.text, 'typed');
    });

    testWidgets('a field with another controller fails in debug mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: VaultFillGroup(
              domain: 'example.com',
              controller: makeVault([]),
              usernameController: TextEditingController(),
              passwordController: TextEditingController(),
              child: VaultFillField(
                child: TextField(controller: TextEditingController()),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isAssertionError);
    });
  });

  group('filling', () {
    testWidgets('a login deleted during the check is not filled', (
      tester,
    ) async {
      final storage = InMemoryVaultStorage([cred('ann@x.com')]);
      final vault = makeVault(
        [],
        storage: storage,
        security: VaultSecurityConfig.biometricProtected(
          authenticator: DeletingAuthenticator(storage),
        ),
      );
      await tester.pumpWidget(Harness(vault: vault));
      await tapUser(tester);
      await tester.tap(find.text('ann@x.com'));
      await tester.pumpAndSettle();
      expect(stateOf(tester).user.text, isEmpty);
      expect(stateOf(tester).pass.text, isEmpty);
    });

    testWidgets('a second fill during a check returns false', (tester) async {
      final auth = SlowAuthenticator();
      final vault = makeVault([
        'ann@x.com',
      ], security: VaultSecurityConfig.biometricProtected(authenticator: auth));
      await tester.pumpWidget(Harness(vault: vault));
      await tester.pumpAndSettle();
      final group = tester.state<VaultFillGroupState>(
        find.byType(VaultFillGroup),
      );
      final first = group.fill(vault.credentials.single);
      expect(group.isFilling, isTrue);
      expect(await group.fill(vault.credentials.single), isFalse);
      auth.gate.complete(VaultAuthResult.success);
      expect(await first, isTrue);
      expect(group.isFilling, isFalse);
      expect(auth.calls, 1);
    });

    testWidgets('isFilling resets when the check throws', (tester) async {
      final vault = makeVault(
        ['ann@x.com'],
        security: VaultSecurityConfig.biometricProtected(
          authenticator: ThrowingAuthenticator(),
        ),
      );
      VaultAuthResult? failure;
      await tester.pumpWidget(
        Harness(vault: vault, onAuthFailed: (r) => failure = r),
      );
      await tester.pumpAndSettle();
      final group = tester.state<VaultFillGroupState>(
        find.byType(VaultFillGroup),
      );
      expect(await group.fill(vault.credentials.single), isFalse);
      expect(group.isFilling, isFalse);
      expect(failure, VaultAuthResult.unavailable);
    });

    testWidgets('cursor ends up at the end of both fields', (tester) async {
      await tester.pumpWidget(Harness(vault: makeVault(['ann@x.com'])));
      await tapUser(tester);
      await tester.tap(find.text('ann@x.com'));
      await tester.pumpAndSettle();
      final state = stateOf(tester);
      expect(state.user.selection.baseOffset, state.user.text.length);
      expect(state.pass.selection.baseOffset, state.pass.text.length);
    });
  });

  group('manager', () {
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return call.method == 'isCaptured' ? false : null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    Future<void> openAndReveal(
      WidgetTester tester,
      VaultFillController vault,
    ) async {
      await tester.pumpWidget(Harness(vault: vault));
      await tester.pumpAndSettle();
      unawaited(
        VaultFill.showManager(tester.element(userField), controller: vault),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(find.text('pw-ann@x.com'), findsOneWidget);
    }

    List<Object?> secureCalls() => [
      for (final call in calls)
        if (call.method == 'setSecure') call.arguments,
    ];

    testWidgets('marks the window secure while a password shows', (
      tester,
    ) async {
      final vault = makeVault(['ann@x.com']);
      await openAndReveal(tester, vault);
      expect(secureCalls(), [true]);
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pumpAndSettle();
      expect(secureCalls(), [true, false]);
    });

    testWidgets('protection can be turned off', (tester) async {
      final vault = makeVault(
        ['ann@x.com'],
        security: const VaultSecurityConfig.encrypted(
          protectRevealedPasswords: false,
        ),
      );
      await openAndReveal(tester, vault);
      expect(secureCalls(), isEmpty);
    });

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      testWidgets('hides passwords when the app becomes ${state.name}', (
        tester,
      ) async {
        await openAndReveal(tester, makeVault(['ann@x.com']));
        const order = [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ];
        final path = order.sublist(0, order.indexOf(state) + 1);
        for (final step in path) {
          tester.binding.handleAppLifecycleStateChanged(step);
        }
        expect(secureCalls().last, false);
        for (final step in [
          ...path.reversed.skip(1),
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(step);
        }
        await tester.pumpAndSettle();
        expect(find.text('pw-ann@x.com'), findsNothing);
        expect(find.byTooltip('Show password'), findsOneWidget);
      });
    }

    for (final message in ['screenshotTaken', 'captureChanged']) {
      testWidgets('hides passwords after $message', (tester) async {
        await openAndReveal(tester, makeVault(['ann@x.com']));
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(message, true)),
          (_) {},
        );
        await tester.pumpAndSettle();
        expect(find.text('pw-ann@x.com'), findsNothing);
      });
    }

    testWidgets('refuses to show a password while the screen is recorded', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => call.method == 'isCaptured',
          );
      final vault = makeVault(['ann@x.com']);
      await tester.pumpWidget(Harness(vault: vault));
      await tester.pumpAndSettle();
      unawaited(
        VaultFill.showManager(tester.element(userField), controller: vault),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(find.text('pw-ann@x.com'), findsNothing);
      expect(find.text('The password could not be shown.'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a screen reader hears "Password hidden", not dots', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final vault = makeVault(['ann@x.com']);
      await tester.pumpWidget(Harness(vault: vault));
      await tester.pumpAndSettle();
      unawaited(
        VaultFill.showManager(tester.element(userField), controller: vault),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Password hidden')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('•')), findsNothing);
      semantics.dispose();
    });

    testWidgets('follows the shared vault when it is replaced', (tester) async {
      await VaultFill.initialize(
        security: VaultSecurityConfig.custom(
          adapter: InMemoryVaultStorage([cred('one')]),
        ),
      );
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: VaultManagerSheet())),
      );
      await tester.pumpAndSettle();
      expect(find.text('one'), findsOneWidget);
      await VaultFill.initialize(
        security: VaultSecurityConfig.custom(
          adapter: InMemoryVaultStorage([cred('two')]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('one'), findsNothing);
      expect(find.text('two'), findsOneWidget);
    });
  });

  group('lifecycle and keys', () {
    testWidgets('popping the page while the list is open leaves nothing', (
      tester,
    ) async {
      final vault = makeVault(['ann@x.com']);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Text('start')),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => Harness(vault: vault)),
        ),
      );
      await tapUser(tester);
      expect(card, findsOneWidget);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      // ignore: invalid_use_of_protected_member
      expect(vault.hasListeners, isFalse);
    });

    testWidgets('typing never reads storage', (tester) async {
      final storage = CountingListStorage([cred('ann@x.com'), cred('bob')]);
      await tester.pumpWidget(Harness(vault: makeVault([], storage: storage)));
      await tapUser(tester);
      final before = storage.lists;
      for (final text in ['a', 'an', 'ann', 'b', '']) {
        await tester.enterText(userField, text);
        await tester.pumpAndSettle();
      }
      expect(storage.lists, before);
    });
  });

  test('other platforms keep logins in memory', () {
    for (final platform in [
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.fuchsia,
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(
        const VaultSecurityConfig.encrypted().createStorage(),
        isA<InMemoryVaultStorage>(),
      );
    }
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(
        const VaultSecurityConfig.encrypted().createStorage(),
        isA<SecureVaultStorage>(),
      );
    }
    debugDefaultTargetPlatformOverride = null;
  });
}

class CountingListStorage extends InMemoryVaultStorage {
  CountingListStorage([super.initial]);

  int lists = 0;

  @override
  Future<List<VaultCredential>> readAllWithoutPasswords() {
    lists++;
    return super.readAllWithoutPasswords();
  }
}
