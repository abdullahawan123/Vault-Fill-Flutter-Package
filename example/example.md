# vault_fill example

This is a complete login page. Copy it into `lib/main.dart` and run it.

1. Type any email and password, then tap **Sign in**.
2. Tap **Save**.
3. Clear both fields, then tap the email field. Your login appears.

```dart
import 'package:material_ui/material_ui.dart';
import 'package:vault_fill/vault_fill.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Step 1: open the vault.
  await VaultFill.initialize();
  runApp(const MaterialApp(home: SimpleLoginPage()));
}

/// A login page with saved logins.
class SimpleLoginPage extends StatefulWidget {
  /// Creates the page.
  const SimpleLoginPage({super.key});

  @override
  State<SimpleLoginPage> createState() => _SimpleLoginPageState();
}

class _SimpleLoginPageState extends State<SimpleLoginPage> {
  static const _domain = 'example.com';

  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    // Check the email and password with your own server here first.

    // Step 3: offer to save the login.
    await VaultFill.promptToSave(
      context,
      domain: _domain,
      username: _email.text,
      password: _password.text,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sign in')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      // Step 2: wrap the form and its fields.
      child: VaultFillGroup(
        domain: _domain,
        usernameController: _email,
        passwordController: _password,
        child: Column(
          children: [
            VaultFillField(
              child: TextField(
                controller: _email,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
            ),
            VaultFillField(
              type: VaultFieldType.password,
              child: TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
            ),
            const SizedBox(height: 24),
            // The button stays off until both fields have text.
            ListenableBuilder(
              listenable: Listenable.merge([_email, _password]),
              builder: (context, _) => FilledButton(
                onPressed: _email.text.trim().isEmpty || _password.text.isEmpty
                    ? null
                    : _signIn,
                child: const Text('Sign in'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
```

The `example` folder also has a larger demo in `lib/main.dart`. It lets you
switch between themes, display modes, save prompts and the biometric lock.
