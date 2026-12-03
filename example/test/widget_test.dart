import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_fill/vault_fill.dart';

void main() {
  testWidgets('sign in, save, then fill in', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DemoApp(storage: InMemoryVaultStorage()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('email')), 'me@x.com');
    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    await tester.enterText(find.byKey(const Key('password')), '');
    await tester.enterText(find.byKey(const Key('email')), 'me');
    await tester.pumpAndSettle();
    await tester.tap(find.text('me@x.com'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextFormField>(
      find.byKey(const Key('password')),
    );
    expect(field.controller!.text, 'secret');

    // Every option can be switched without errors.
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    for (final label in [
      'Light',
      'Same as phone',
      'Bottom sheet',
      'Best for screen',
      'Dialog',
    ]) {
      await tester.tap(find.widgetWithText(ChoiceChip, label));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Biometric lock'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
