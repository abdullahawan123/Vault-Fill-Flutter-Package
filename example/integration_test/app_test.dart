import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_fill/vault_fill.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real device storage saves, reloads, updates and clears', (
    tester,
  ) async {
    const name = 'integration_test';
    final first = VaultFillController(
      storage: const SecureVaultStorage(namespace: name),
    );
    await first.clear();
    for (final password in ['one', 'two']) {
      await first.save(
        domain: 'example.com',
        username: 'a@x.com',
        password: password,
      );
    }
    first.dispose();

    final second = VaultFillController(
      storage: const SecureVaultStorage(namespace: name),
    );
    await second.ensureLoaded();
    expect(second.credentials, hasLength(1));
    final full = await second.unlock(second.credentials.single);
    expect(full!.password, 'two');
    await second.clear();
    expect(second.credentials, isEmpty);
    second.dispose();
  });

  testWidgets('the dropdown fills both fields', (tester) async {
    final storage = InMemoryVaultStorage([
      VaultCredential(
        domain: 'demo.example.com',
        username: 'me@x.com',
        password: 'secret',
      ),
    ]);
    await tester.pumpWidget(DemoApp(storage: storage));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('email')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('me@x.com'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextFormField>(
      find.byKey(const Key('password')),
    );
    expect(field.controller!.text, 'secret');
  });
}
