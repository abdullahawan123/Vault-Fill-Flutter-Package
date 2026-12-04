import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_fill/src/widgets/chrome_dropdown_overlay.dart';
import 'package:vault_fill/vault_fill.dart';

class FakeAuthenticator implements VaultAuthenticator {
  FakeAuthenticator(this.result);
  VaultAuthResult result;

  @override
  Future<VaultAuthResult> authenticate(String reason) async => result;
}

VaultCredential cred(String user) => VaultCredential(
  domain: 'example.com',
  username: user,
  password: 'pw-$user',
);

class Harness extends StatefulWidget {
  const Harness({
    super.key,
    required this.vault,
    this.mode = VaultDisplayMode.overlay,
    this.topSpace = 20,
    this.style = const VaultDropdownStyle(),
    this.themeMode = VaultThemeMode.dark,
    this.onComplete,
    this.onAuthFailed,
  });

  final VaultFillController vault;
  final VaultDisplayMode mode;
  final double topSpace;
  final VaultDropdownStyle style;
  final VaultThemeMode themeMode;
  final ValueChanged<VaultCredential>? onComplete;
  final ValueChanged<VaultAuthResult>? onAuthFailed;

  @override
  State<Harness> createState() => HarnessState();
}

class HarnessState extends State<Harness> {
  final user = TextEditingController();
  final pass = TextEditingController();
  final focus = FocusNode();

  @override
  void dispose() {
    user.dispose();
    pass.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: VaultFillGroup(
        domain: 'example.com',
        controller: widget.vault,
        usernameController: user,
        passwordController: pass,
        displayMode: widget.mode,
        style: widget.style,
        themeMode: widget.themeMode,
        onAutofillComplete: widget.onComplete,
        onAuthenticationFailed: widget.onAuthFailed,
        child: SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(height: widget.topSpace),
              VaultFillField(
                child: TextField(
                  key: const Key('user'),
                  controller: user,
                  focusNode: focus,
                ),
              ),
              VaultFillField(
                type: VaultFieldType.password,
                child: TextField(
                  key: const Key('pass'),
                  controller: pass,
                  obscureText: true,
                ),
              ),
              const SizedBox(height: 1500),
            ],
          ),
        ),
      ),
    ),
  );
}

final userField = find.byKey(const Key('user'));
final card = find.byType(ChromeDropdownCard);

void main() {
  VaultFillController makeVault(
    List<String> users, {
    VaultSecurityConfig security = const VaultSecurityConfig.encrypted(),
  }) {
    final vault = VaultFillController(
      security: security,
      storage: InMemoryVaultStorage(users.map(cred)),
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

  testWidgets('opens on focus, below the field, and closes outside', (
    tester,
  ) async {
    await tester.pumpWidget(Harness(vault: makeVault(['ann@x.com'])));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await tapUser(tester);
    expect(find.text('ann@x.com'), findsOneWidget);
    expect(find.text(kVaultPasswordMask), findsOneWidget);
    expect(find.text('Manage passwords...'), findsOneWidget);
    expect(
      tester.getTopLeft(card),
      tester.getBottomLeft(userField) + const Offset(0, 4),
    );
    expect(tester.getSize(card).width, tester.getSize(userField).width);
    await tester.tapAt(const Offset(400, 590));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  testWidgets('stays closed when nothing is saved', (tester) async {
    await tester.pumpWidget(Harness(vault: makeVault([])));
    await tapUser(tester);
    expect(card, findsNothing);
  });

  testWidgets('appears when a login is saved while focused', (tester) async {
    final vault = makeVault([]);
    await tester.pumpWidget(Harness(vault: vault));
    await tapUser(tester);
    await vault.save(domain: 'example.com', username: 'a', password: 'b');
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
  });

  testWidgets('filters while typing', (tester) async {
    await tester.pumpWidget(
      Harness(vault: makeVault(['ann@x.com', 'bob@x.com'])),
    );
    await tapUser(tester);
    expect(find.text('bob@x.com'), findsOneWidget);
    await tester.enterText(userField, 'AN');
    await tester.pumpAndSettle();
    expect(find.text('ann@x.com'), findsOneWidget);
    expect(find.text('bob@x.com'), findsNothing);
    await tester.enterText(userField, 'zzz');
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await tester.enterText(userField, '');
    await tester.pumpAndSettle();
    expect(find.text('bob@x.com'), findsOneWidget);
  });

  testWidgets('fills both fields, reports it, and stays closed', (
    tester,
  ) async {
    VaultCredential? filled;
    await tester.pumpWidget(
      Harness(vault: makeVault(['ann@x.com']), onComplete: (c) => filled = c),
    );
    await tapUser(tester);
    await tester.tap(find.text('ann@x.com'));
    await tester.pumpAndSettle();
    expect(stateOf(tester).user.text, 'ann@x.com');
    expect(stateOf(tester).pass.text, 'pw-ann@x.com');
    expect(filled!.password, 'pw-ann@x.com');
    expect(card, findsNothing);
    await tester.tap(userField);
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
  });

  testWidgets('password field also opens the list', (tester) async {
    await tester.pumpWidget(Harness(vault: makeVault(['ann@x.com'])));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pass')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ann@x.com'));
    await tester.pumpAndSettle();
    expect(stateOf(tester).user.text, 'ann@x.com');
  });

  testWidgets('typing a password closes the list', (tester) async {
    await tester.pumpWidget(Harness(vault: makeVault(['ann@x.com'])));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('pass'));
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
    await tester.enterText(field, 'mine');
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(stateOf(tester).pass.text, 'mine');
  });

  testWidgets('a failed biometric check fills nothing', (tester) async {
    VaultAuthResult? failure;
    final auth = FakeAuthenticator(VaultAuthResult.denied);
    await tester.pumpWidget(
      Harness(
        vault: makeVault(
          ['ann@x.com'],
          security: VaultSecurityConfig.biometricProtected(authenticator: auth),
        ),
        onAuthFailed: (r) => failure = r,
      ),
    );
    await tapUser(tester);
    await tester.tap(find.text('ann@x.com'));
    await tester.pumpAndSettle();
    expect(stateOf(tester).pass.text, isEmpty);
    expect(failure, VaultAuthResult.denied);
    auth.result = VaultAuthResult.success;
    await tester.tap(userField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ann@x.com'));
    await tester.pumpAndSettle();
    expect(stateOf(tester).pass.text, 'pw-ann@x.com');
  });

  testWidgets('flips above near the bottom of the screen', (tester) async {
    await tester.pumpWidget(
      Harness(vault: makeVault(['ann@x.com']), topSpace: 500),
    );
    await tapUser(tester);
    expect(
      tester.getBottomLeft(card),
      tester.getTopLeft(userField) - const Offset(0, 4),
    );
  });

  testWidgets('flips above when the keyboard opens', (tester) async {
    await tester.pumpWidget(
      Harness(vault: makeVault(['ann@x.com']), topSpace: 260),
    );
    await tapUser(tester);
    expect(tester.getTopLeft(card).dy, greaterThan(260));
    tester.view.viewInsets = const FakeViewPadding(bottom: 250 * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(card).dy,
      lessThanOrEqualTo(tester.getTopLeft(userField).dy),
    );
  });

  testWidgets('follows scrolling and hides off screen', (tester) async {
    await tester.pumpWidget(
      Harness(vault: makeVault(['ann@x.com']), topSpace: 250),
    );
    await tapUser(tester);
    final position = tester
        .state<ScrollableState>(
          find.ancestor(of: userField, matching: find.byType(Scrollable)).first,
        )
        .position;
    position.jumpTo(100);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(card).dy, tester.getBottomLeft(userField).dy + 4);
    position.jumpTo(600);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    position.jumpTo(100);
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
  });

  testWidgets('arrow keys, Enter and Escape work', (tester) async {
    await tester.pumpWidget(
      Harness(vault: makeVault(['ann@x.com', 'bob@x.com'])),
    );
    await tapUser(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await tester.tap(userField);
    await tester.pumpAndSettle();
    final shown = tester.widget<ChromeDropdownCard>(card).credentials;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(stateOf(tester).user.text, shown[1].username);
  });

  testWidgets('limits visible rows and uses a custom row', (tester) async {
    await tester.pumpWidget(
      Harness(
        vault: makeVault([for (var i = 0; i < 9; i++) 'u$i']),
        style: VaultDropdownStyle(
          maxVisibleItems: 2,
          itemHeight: 50,
          showCaret: false,
          showManageFooter: false,
          itemBuilder: (context, c, highlighted, select) =>
              TextButton(onPressed: select, child: Text('row ${c.username}')),
        ),
      ),
    );
    await tapUser(tester);
    expect(tester.getSize(card).height, 100);
    await tester.tap(find.textContaining('row u').first);
    await tester.pumpAndSettle();
    expect(stateOf(tester).pass.text, startsWith('pw-u'));
  });

  testWidgets('a wide custom width stays on screen', (tester) async {
    await tester.pumpWidget(
      Harness(
        vault: makeVault(['a']),
        style: const VaultDropdownStyle(width: 2000),
      ),
    );
    await tapUser(tester);
    expect(tester.getTopLeft(card).dx, 8);
    expect(tester.getSize(card).width, 784);
  });

  testWidgets('follows the device theme', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      Harness(vault: makeVault(['a']), themeMode: VaultThemeMode.system),
    );
    await tapUser(tester);
    expect(tester.widget<ChromeDropdownCard>(card).palette, VaultPalette.light);
  });

  testWidgets('bottom sheet fills fields and does not reopen', (tester) async {
    await tester.pumpWidget(
      Harness(
        vault: makeVault(['ann@x.com']),
        mode: VaultDisplayMode.bottomSheet,
      ),
    );
    await tapUser(tester);
    expect(find.text('Use a saved password?'), findsOneWidget);
    await tester.tapAt(const Offset(400, 10));
    await tester.pumpAndSettle();
    expect(find.text('Use a saved password?'), findsNothing);
    await tester.tap(userField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ann@x.com'));
    await tester.pumpAndSettle();
    expect(stateOf(tester).pass.text, 'pw-ann@x.com');
    expect(find.text('Use a saved password?'), findsNothing);
  });

  testWidgets('adaptive mode depends on the screen width', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Harness(vault: makeVault(['a']), mode: VaultDisplayMode.adaptive),
    );
    await tapUser(tester);
    expect(find.text('Use a saved password?'), findsOneWidget);
  });

  testWidgets('can be removed while open', (tester) async {
    final vault = makeVault(['ann@x.com']);
    await tester.pumpWidget(Harness(vault: vault));
    await tapUser(tester);
    await tester.pumpWidget(const SizedBox());
    await vault.save(domain: 'example.com', username: 'b', password: 'c');
    await tester.pumpAndSettle();
    // ignore: invalid_use_of_protected_member
    expect(vault.hasListeners, isFalse);
  });

  testWidgets('manager reveals, copies, and deletes', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final vault = makeVault(['ann@x.com']);
    await tester.pumpWidget(Harness(vault: vault));
    await tapUser(tester);
    await tester.tap(find.text('Manage passwords...'));
    await tester.pumpAndSettle();
    expect(find.text('Saved passwords'), findsOneWidget);
    expect(card, findsNothing);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(find.text('pw-ann@x.com'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy ann@x.com'));
    await tester.pump();
    expect(copied, 'ann@x.com');
    await tester.tap(find.byTooltip('Delete ann@x.com'));
    await tester.pumpAndSettle();
    expect(vault.credentials, hasLength(1));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(vault.credentials, isEmpty);
    expect(find.text('No saved passwords yet'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a forgotten login leaves the open list', (tester) async {
    final vault = makeVault(['ann@x.com', 'bob@x.com']);
    await tester.pumpWidget(Harness(vault: vault));
    await tapUser(tester);
    expect(find.text('ann@x.com'), findsOneWidget);
    await VaultFill.forget(
      domain: 'example.com',
      username: 'ann@x.com',
      controller: vault,
    );
    await tester.pumpAndSettle();
    expect(find.text('ann@x.com'), findsNothing);
    expect(find.text('bob@x.com'), findsOneWidget);
    await VaultFill.clear(controller: vault);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  group('promptToSave', () {
    Future<VaultSaveResult> Function(VaultSavePrompt) start(
      WidgetTester tester,
      VaultFillController vault,
    ) =>
        (prompt) => VaultFill.promptToSave(
          tester.element(userField),
          domain: 'example.com',
          username: 'new@x.com',
          password: 'secret',
          prompt: prompt,
          controller: vault,
        );

    for (final prompt in [
      VaultSavePrompt.banner,
      VaultSavePrompt.bottomSheet,
      VaultSavePrompt.dialog,
    ]) {
      testWidgets('${prompt.name}: save, then unchanged', (tester) async {
        final vault = makeVault([]);
        await tester.pumpWidget(Harness(vault: vault));
        final ask = start(tester, vault);
        final result = ask(prompt);
        await tester.pumpAndSettle();
        expect(find.text('Save password?'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(await result, VaultSaveResult.saved);
        expect(vault.credentials.single.username, 'new@x.com');
        expect(await ask(prompt), VaultSaveResult.unchanged);
        await tester.pumpAndSettle();
        expect(find.text('Save password?'), findsNothing);
      });

      testWidgets('${prompt.name}: never', (tester) async {
        final vault = makeVault([]);
        await tester.pumpWidget(Harness(vault: vault));
        final ask = start(tester, vault);
        final result = ask(prompt);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Never'));
        await tester.pumpAndSettle();
        expect(await result, VaultSaveResult.never);
        expect(await ask(prompt), VaultSaveResult.never);
        expect(vault.credentials, isEmpty);
        await vault.unblock('example.com');
        expect(await vault.isBlocked('example.com'), isFalse);
      });
    }

    testWidgets('silent saves right away', (tester) async {
      final vault = makeVault([]);
      await tester.pumpWidget(Harness(vault: vault));
      expect(
        await start(tester, vault)(VaultSavePrompt.silent),
        VaultSaveResult.saved,
      );
    });

    testWidgets('offers an update for a changed password', (tester) async {
      final vault = makeVault(['new@x.com']);
      await tester.pumpWidget(Harness(vault: vault));
      final result = start(tester, vault)(VaultSavePrompt.banner);
      await tester.pumpAndSettle();
      expect(find.text('Update password?'), findsOneWidget);
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(await result, VaultSaveResult.saved);
      expect(vault.credentials, hasLength(1));
    });

    testWidgets('banner survives leaving the login page and times out', (
      tester,
    ) async {
      final vault = makeVault([]);
      await tester.pumpWidget(Harness(vault: vault));
      final result = start(tester, vault)(VaultSavePrompt.banner);
      Navigator.of(tester.element(userField)).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const Text('home')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Save password?'), findsOneWidget);
      await tester.pump(const Duration(seconds: 13));
      expect(await result, VaultSaveResult.dismissed);
      expect(find.text('Save password?'), findsNothing);
    });

    testWidgets('a new banner replaces the old one', (tester) async {
      final vault = makeVault([]);
      await tester.pumpWidget(Harness(vault: vault));
      final first = start(tester, vault)(VaultSavePrompt.banner);
      await tester.pumpAndSettle();
      final second = start(tester, vault)(VaultSavePrompt.banner);
      await tester.pumpAndSettle();
      expect(await first, VaultSaveResult.dismissed);
      expect(find.text('Save password?'), findsOneWidget);
      await tester.tap(find.text('Save'));
      expect(await second, VaultSaveResult.saved);
      await tester.pumpAndSettle();
    });
  });
}
