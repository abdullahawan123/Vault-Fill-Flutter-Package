import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_fill/testing.dart';
import 'package:vault_fill/vault_fill.dart';

import 'support.dart';

const canary = 'S3cr3t-CANARY';

class BrokenStorage extends InMemoryVaultStorage {
  BrokenStorage([super.initial]);

  bool broken = false;

  @override
  Future<VaultCredential?> read(String id) async {
    if (broken) throw StateError('storage is broken');
    return super.read(id);
  }

  @override
  Future<void> write(VaultCredential credential) async {
    if (broken) throw StateError('storage is broken');
    return super.write(credential);
  }
}

void main() {
  final logs = <String>[];
  late DebugPrintCallback oldPrint;
  late FlutterExceptionHandler? oldOnError;

  setUp(() {
    logs.clear();
    FlutterSecureStorage.setMockInitialValues({});
  });

  void expectClean(Iterable<String> texts) {
    for (final text in texts) {
      expect(text, isNot(contains(canary)));
    }
  }

  Future<void> catchingErrors(Future<void> Function() body) async {
    oldOnError = FlutterError.onError;
    final printBefore = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add('$message');
    FlutterError.onError = (details) {
      logs
        ..add(details.toString())
        ..add('${details.exception}')
        ..add(details.toStringShort());
    };
    try {
      await body();
    } finally {
      FlutterError.onError = oldOnError;
      debugPrint = printBefore;
    }
  }

  test('model, storage and controller never show the password', () async {
    oldPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add('$message');
    addTearDown(() => debugPrint = oldPrint);
    final login = VaultCredential(
      domain: 'example.com',
      username: 'ann',
      password: canary,
    );
    logs
      ..add('$login')
      ..add('${login.toJson()}')
      ..add('${login.withoutPassword().toJsonWithPassword()}');

    const storage = SecureVaultStorage();
    final vault = VaultFillController(storage: storage);
    addTearDown(vault.dispose);
    final saved = await vault.save(
      domain: 'example.com',
      username: 'ann',
      password: canary,
    );
    logs
      ..add('$saved')
      ..add(saved.password)
      ..add('${vault.credentials}')
      ..add('$vault');

    for (final (domain, user, password) in [
      ('', 'ann', canary),
      ('example.com', '', canary),
      ('https://', 'ann', canary),
    ]) {
      try {
        await vault.save(domain: domain, username: user, password: password);
      } on ArgumentError catch (error) {
        logs
          ..add('$error')
          ..add('${error.invalidValue}')
          ..add('${error.message}');
      }
    }

    final raw = await const FlutterSecureStorage().readAll();
    raw['vault_fill.default.index'] = '{oops $canary';
    FlutterSecureStorage.setMockInitialValues(raw);
    try {
      await vault.reload();
    } on VaultStorageException catch (error) {
      logs
        ..add('$error')
        ..add(error.message);
    }

    expectClean(logs);
  });

  testWidgets('filling, revealing and errors never log the password', (
    tester,
  ) async {
    await catchingErrors(() async {
      final storage = BrokenStorage([
        VaultCredential(
          domain: 'example.com',
          username: 'ann',
          password: canary,
        ),
      ]);
      final vault = VaultFillController(
        security: VaultSecurityConfig.biometricProtected(
          authenticator: FakeVaultAuthenticator(VaultAuthResult.success),
        ),
        storage: storage,
      );
      addTearDown(vault.dispose);
      final completed = <VaultCredential>[];
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(Harness(vault: vault, onComplete: completed.add));
      await tester.pumpAndSettle();
      await tester.tap(userField);
      await tester.pumpAndSettle();
      logs.add(_semanticsText(tester));
      await tester.tap(find.text('ann'));
      await tester.pumpAndSettle();
      expect(
        tester.state<HarnessState>(find.byType(Harness)).pass.text,
        canary,
      );
      logs.addAll(completed.map((c) => '$c ${c.password} ${c.toJson()}'));

      unawaited(
        VaultFill.showManager(tester.element(userField), controller: vault),
      );
      await tester.pumpAndSettle();
      logs.add(_semanticsText(tester));
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(VaultManagerSheet),
          matching: find.text(canary),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      storage.broken = true;
      final state = tester.state<HarnessState>(find.byType(Harness));
      state.pass.clear();
      state.user.clear();
      await tester.tap(userField);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: card, matching: find.text('ann')));
      await tester.pumpAndSettle();

      try {
        await VaultFill.promptToSave(
          tester.element(userField),
          domain: 'example.com',
          username: 'ann',
          password: canary,
          controller: vault,
        );
      } on Object catch (error) {
        logs.add('$error');
      }
      semantics.dispose();
    });
    expect(logs.where((l) => l.contains('storage is broken')), isNotEmpty);
    expectClean(logs);
  });
}

String _semanticsText(WidgetTester tester) {
  final buffer = StringBuffer();
  void visit(SemanticsNode node) {
    buffer
      ..writeln(node.label)
      ..writeln(node.value)
      ..writeln(node.hint)
      ..writeln(node.tooltip);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  final root =
      tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (root != null) visit(root);
  return buffer.toString();
}
