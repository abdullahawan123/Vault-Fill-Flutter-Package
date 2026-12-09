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
    this.vault,
    this.mode = VaultDisplayMode.overlay,
    this.topSpace = 20,
    this.style,
    this.themeMode,
    this.onComplete,
    this.onAuthFailed,
    this.passwordType = VaultFieldType.password,
    this.direction = TextDirection.ltr,
    this.appTheme,
    this.wrap,
  });

  final VaultFillController? vault;
  final VaultDisplayMode mode;
  final double topSpace;
  final VaultDropdownStyle? style;
  final VaultThemeMode? themeMode;
  final ValueChanged<VaultCredential>? onComplete;
  final ValueChanged<VaultAuthResult>? onAuthFailed;
  final VaultFieldType? passwordType;
  final TextDirection direction;
  final ThemeData? appTheme;
  final Widget Function(Widget child)? wrap;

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
    theme: widget.appTheme,
    builder: (context, child) => Directionality(
      textDirection: widget.direction,
      child: widget.wrap?.call(child!) ?? child!,
    ),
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
                type: widget.passwordType,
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

final passField = find.byKey(const Key('pass'));
