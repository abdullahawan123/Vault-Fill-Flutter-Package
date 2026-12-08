import 'package:flutter_test/flutter_test.dart';
import 'package:vault_fill/vault_fill.dart';

VaultCredential cred(String user, [String password = 'pw']) =>
    VaultCredential(domain: 'example.com', username: user, password: password);

class FakeAuthenticator implements VaultAuthenticator {
  FakeAuthenticator(this.result);
  VaultAuthResult result;
  int calls = 0;

  @override
  Future<VaultAuthResult> authenticate(String reason) async {
    calls++;
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VaultCredential', () {
    test('survives a JSON round trip', () {
      final item = cred('a@x.com').copyWith(displayName: 'Ann');
      expect(
        VaultCredential.fromJson(item.toJsonWithPassword()).contentEquals(item),
        isTrue,
      );
    });

    test('never prints the password', () {
      expect(cred('a', 'hunter2').toString(), isNot(contains('hunter2')));
    });
  });

  group('VaultFillController', () {
    test('updates duplicates instead of adding rows', () async {
      final storage = InMemoryVaultStorage([
        VaultCredential(
          domain: 'example.com',
          username: 'a@x.com',
          password: 'old',
          displayName: 'Ann',
          createdAt: DateTime(2020),
          lastUsed: DateTime(2020),
        ),
      ]);
      final vault = VaultFillController(storage: storage);
      addTearDown(vault.dispose);
      await vault.save(
        domain: 'https://www.example.com/login',
        username: ' A@X.com ',
        password: 'new',
      );
      final item = (await storage.readAll()).single;
      expect(item.password, 'new');
      expect(item.displayName, 'Ann');
      expect(item.createdAt, DateTime(2020));
      expect(item.lastUsed.isAfter(DateTime(2020)), isTrue);
    });

    test('lists newest first, without passwords, and searches', () async {
      final storage = InMemoryVaultStorage([
        for (final (user, year) in [('old@x.com', 2020), ('new@y.com', 2022)])
          VaultCredential(
            domain: 'example.com',
            username: user,
            password: 'pw',
            lastUsed: DateTime(year),
          ),
      ]);
      final vault = VaultFillController(storage: storage);
      addTearDown(vault.dispose);
      await vault.ensureLoaded();
      expect(vault.credentials.map((c) => c.username), [
        'new@y.com',
        'old@x.com',
      ]);
      expect(vault.credentials.map((c) => c.password), everyElement(''));
      expect(vault.search('example.com', 'OLD').single.username, 'old@x.com');
      expect(vault.search('other.com'), isEmpty);
      await vault.markUsed(vault.search('example.com', 'old').single);
      expect(vault.credentials.first.username, 'old@x.com');
    });

    test('rejects empty values', () async {
      final vault = VaultFillController(storage: InMemoryVaultStorage());
      addTearDown(vault.dispose);
      for (final (domain, user, password) in [
        ('', 'a', 'b'),
        ('a', ' ', 'b'),
        ('a', 'b', ''),
      ]) {
        await expectLater(
          vault.save(domain: domain, username: user, password: password),
          throwsArgumentError,
        );
      }
    });

    test('unlock and reveal obey the biometric check', () async {
      final auth = FakeAuthenticator(VaultAuthResult.denied);
      final vault = VaultFillController(
        security: VaultSecurityConfig.biometricProtected(authenticator: auth),
        storage: InMemoryVaultStorage([cred('a', 'secret')]),
      );
      addTearDown(vault.dispose);
      await vault.ensureLoaded();
      final item = vault.credentials.single;
      expect(await vault.unlock(item), isNull);
      auth.result = VaultAuthResult.unavailable;
      expect(await vault.reveal(item), isNull);
      auth.result = VaultAuthResult.success;
      expect((await vault.unlock(item))!.password, 'secret');
      expect(auth.calls, 3);
    });

    test('encrypted mode does not ask for a check', () async {
      final auth = FakeAuthenticator(VaultAuthResult.denied);
      final vault = VaultFillController(
        security: VaultSecurityConfig.encrypted(authenticator: auth),
        storage: InMemoryVaultStorage([cred('a', 'secret')]),
      );
      addTearDown(vault.dispose);
      expect((await vault.unlock(cred('a')))!.password, 'secret');
      expect(auth.calls, 0);
    });

    test('forget deletes one login, matching like save does', () async {
      final vault = VaultFillController(
        storage: InMemoryVaultStorage([cred('ann@x.com'), cred('bob@x.com')]),
      );
      addTearDown(vault.dispose);
      expect(
        await vault.forget(
          domain: 'https://www.example.com/login',
          username: ' ANN@x.com ',
        ),
        isTrue,
      );
      expect(vault.credentials.single.username, 'bob@x.com');
      expect(
        await vault.forget(domain: 'example.com', username: 'ann@x.com'),
        isFalse,
      );
    });

    test('clear can keep "Never" choices', () async {
      final storage = InMemoryVaultStorage([cred('a')]);
      final vault = VaultFillController(storage: storage);
      addTearDown(vault.dispose);
      await vault.block('other.com');
      await vault.clear(keepNeverChoices: true);
      expect(await storage.readAll(), isEmpty);
      expect(vault.blockedDomains, {'other.com'});
      await vault.clear();
      expect(vault.blockedDomains, isEmpty);
    });

    test('can be disposed while loading', () async {
      final vault = VaultFillController(storage: InMemoryVaultStorage());
      final loading = vault.ensureLoaded();
      vault.dispose();
      await loading;
    });
  });
}
