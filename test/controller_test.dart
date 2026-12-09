import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_fill/vault_fill.dart';

VaultCredential cred(String user, [String password = 'pw']) =>
    VaultCredential(domain: 'example.com', username: user, password: password);

class FakeAuthenticator implements VaultAuthenticator, VaultAvailabilityCheck {
  FakeAuthenticator(this.result, {this.available = true});

  VaultAuthResult result;
  bool available;
  Object? error;
  final List<String> reasons = [];

  @override
  Future<VaultAuthResult> authenticate(String reason) async {
    reasons.add(reason);
    if (error case final error?) throw error;
    return result;
  }

  @override
  Future<bool> canAuthenticate() async => available;
}

class PlainAuthenticator implements VaultAuthenticator {
  @override
  Future<VaultAuthResult> authenticate(String reason) async =>
      VaultAuthResult.unavailable;
}

class CountingStorage extends InMemoryVaultStorage {
  CountingStorage([super.initial]);

  int readAllCalls = 0;
  int readCalls = 0;
  int clearCalls = 0;
  int clearCredentialsCalls = 0;
  Completer<void>? listGate;

  @override
  Future<List<VaultCredential>> readAll() {
    readAllCalls++;
    return super.readAll();
  }

  @override
  Future<VaultCredential?> read(String id) {
    readCalls++;
    return super.read(id);
  }

  @override
  Future<List<VaultCredential>> readAllWithoutPasswords() async {
    final items = await super.readAllWithoutPasswords();
    final gate = listGate;
    if (gate != null) {
      listGate = null;
      await gate.future;
    }
    return items;
  }

  @override
  Future<void> clear() {
    clearCalls++;
    return super.clear();
  }

  @override
  Future<void> clearCredentials() {
    clearCredentialsCalls++;
    return super.clearCredentials();
  }
}

class BasicStorage implements VaultStorageAdapter {
  final Map<String, VaultCredential> items = {};
  Set<String> blocked = {};

  @override
  Future<List<VaultCredential>> readAll() async => items.values.toList();

  @override
  Future<void> write(VaultCredential credential) async =>
      items[credential.id] = credential;

  @override
  Future<void> delete(String id) async => items.remove(id);

  @override
  Future<Set<String>> readBlockedDomains() async => {...blocked};

  @override
  Future<void> writeBlockedDomains(Set<String> domains) async =>
      blocked = {...domains};

  @override
  Future<void> clear() async {
    items.clear();
    blocked = {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  VaultFillController make({
    VaultStorageAdapter? storage,
    VaultSecurityConfig security = const VaultSecurityConfig.encrypted(),
  }) {
    final vault = VaultFillController(
      security: security,
      storage: storage ?? InMemoryVaultStorage(),
    );
    addTearDown(vault.dispose);
    return vault;
  }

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
    final vault = make(storage: storage);
    final saved = await vault.save(
      domain: 'https://www.example.com/login',
      username: ' A@X.com ',
      password: 'new',
    );
    expect(saved.password, isEmpty);
    final item = (await storage.readAll()).single;
    expect(item.password, 'new');
    expect(item.displayName, 'Ann');
    expect(item.createdAt, DateTime(2020));
    expect(item.lastUsed.isAfter(DateTime(2020)), isTrue);
  });

  test('a display name replaces the saved one, and null keeps it', () async {
    final vault = make();
    await vault.save(domain: 'a.com', username: 'u', password: 'p');
    expect(vault.credentials.single.displayName, isNull);
    await vault.save(
      domain: 'a.com',
      username: 'u',
      password: 'p',
      displayName: 'Work',
    );
    expect(vault.credentials.single.displayName, 'Work');
    await vault.save(domain: 'a.com', username: 'u', password: 'q');
    expect(vault.credentials.single.displayName, 'Work');
    await vault.save(
      domain: 'a.com',
      username: 'u',
      password: 'q',
      displayName: 'Home',
    );
    expect(vault.credentials.single.displayName, 'Home');
  });

  test('lists newest first, without passwords, and searches', () async {
    final vault = make(
      storage: InMemoryVaultStorage([
        for (final (user, year) in [('old@x.com', 2020), ('new@y.com', 2022)])
          VaultCredential(
            domain: 'example.com',
            username: user,
            password: 'pw',
            lastUsed: DateTime(year),
          ),
      ]),
    );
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

  test('search before loading fails loudly in debug mode', () {
    final vault = make();
    expect(() => vault.search('example.com'), throwsAssertionError);
  });

  test('rejects empty values without showing the password', () async {
    final vault = make();
    for (final (domain, user, password) in [
      ('', 'a', 'b'),
      ('https://', 'a', 'b'),
      ('a', ' ', 'b'),
      ('a', 'b', ''),
    ]) {
      await expectLater(
        vault.save(domain: domain, username: user, password: password),
        throwsArgumentError,
      );
    }
    await expectLater(vault.block('  '), throwsArgumentError);
  });

  test('unlock and reveal obey the check', () async {
    final auth = FakeAuthenticator(VaultAuthResult.denied);
    final vault = make(
      security: VaultSecurityConfig.biometricProtected(authenticator: auth),
      storage: InMemoryVaultStorage([cred('a', 'secret')]),
    );
    await vault.ensureLoaded();
    final item = vault.credentials.single;
    expect(await vault.unlock(item), isNull);
    expect(vault.lastAuthResult, VaultAuthResult.denied);
    auth.result = VaultAuthResult.unavailable;
    expect(await vault.reveal(item), isNull);
    auth.result = VaultAuthResult.success;
    expect((await vault.unlock(item))!.password, 'secret');
    expect(auth.reasons, hasLength(3));
  });

  test('an authenticator that throws counts as unavailable', () async {
    final auth = FakeAuthenticator(VaultAuthResult.success)
      ..error = StateError('boom');
    final vault = make(
      security: VaultSecurityConfig.biometricProtected(authenticator: auth),
      storage: InMemoryVaultStorage([cred('a')]),
    );
    expect(await vault.unlock(cred('a')), isNull);
    expect(vault.lastAuthResult, VaultAuthResult.unavailable);
  });

  test('the check message is never empty', () async {
    final auth = FakeAuthenticator(VaultAuthResult.success);
    final storage = InMemoryVaultStorage([cred('a')]);
    final plain = make(
      security: VaultSecurityConfig.biometricProtected(authenticator: auth),
      storage: storage,
    );
    await plain.unlock(cred('a'));
    await plain.unlock(cred('a'), reason: '  ');
    await plain.unlock(cred('a'), reason: 'Bitte bestätigen');
    final fixed = make(
      security: VaultSecurityConfig.biometricProtected(
        authenticator: auth,
        authenticationReason: 'Unlock the till',
      ),
      storage: storage,
    );
    await fixed.unlock(cred('a'), reason: 'ignored');
    final blank = make(
      security: VaultSecurityConfig.biometricProtected(
        authenticator: auth,
        authenticationReason: ' ',
      ),
      storage: storage,
    );
    await blank.unlock(cred('a'));
    expect(auth.reasons, [
      VaultSecurityConfig.defaultReason,
      VaultSecurityConfig.defaultReason,
      'Bitte bestätigen',
      'Unlock the till',
      VaultSecurityConfig.defaultReason,
    ]);
  });

  test('encrypted mode can ask only when filling', () async {
    final auth = FakeAuthenticator(VaultAuthResult.denied);
    final vault = make(
      security: VaultSecurityConfig.encrypted(
        authenticator: auth,
        authenticateOnFill: true,
      ),
      storage: InMemoryVaultStorage([cred('a', 'secret')]),
    );
    expect(vault.security.mode, StorageMode.encrypted);
    expect(await vault.unlock(cred('a')), isNull);
    expect((await vault.reveal(cred('a')))!.password, 'secret');
    expect(auth.reasons, hasLength(1));
  });

  test('encrypted mode does not ask by default', () async {
    final auth = FakeAuthenticator(VaultAuthResult.denied);
    final vault = make(
      security: VaultSecurityConfig.encrypted(authenticator: auth),
      storage: InMemoryVaultStorage([cred('a', 'secret')]),
    );
    expect((await vault.unlock(cred('a')))!.password, 'secret');
    expect(auth.reasons, isEmpty);
  });

  test('canFill asks the authenticator only when filling needs it', () async {
    final auth = FakeAuthenticator(VaultAuthResult.success, available: false);
    expect(
      await make(security: VaultSecurityConfig.encrypted(authenticator: auth))
          .canFill(),
      isTrue,
    );
    expect(
      await make(
        security: VaultSecurityConfig.biometricProtected(authenticator: auth),
      ).canFill(),
      isFalse,
    );
    auth.available = true;
    expect(
      await make(
        security: VaultSecurityConfig.biometricProtected(authenticator: auth),
      ).canFill(),
      isTrue,
    );
    expect(
      await make(
        security: VaultSecurityConfig.biometricProtected(
          authenticator: PlainAuthenticator(),
        ),
      ).canFill(),
      isTrue,
    );
  });

  test('listing reads no password and unlock reads exactly one', () async {
    final storage = CountingStorage([cred('a'), cred('b'), cred('c')]);
    final vault = make(storage: storage);
    await vault.ensureLoaded();
    await vault.reload();
    expect(storage.readAllCalls, 0);
    expect(storage.readCalls, 0);
    expect((await vault.unlock(cred('b')))!.password, 'pw');
    expect(storage.readAllCalls, 0);
    expect(storage.readCalls, 1);
  });

  test('a basic adapter without the extra methods still works', () async {
    final storage = BasicStorage();
    final vault = make(storage: storage);
    await vault.save(domain: 'example.com', username: 'a', password: 'p');
    await vault.save(domain: 'example.com', username: 'b', password: 'q');
    await vault.block('never.com');
    expect(vault.credentials.map((c) => c.password), everyElement(isEmpty));
    expect((await vault.unlock(cred('b')))!.password, 'q');
    expect(await vault.forget(domain: 'example.com', username: 'a'), isTrue);
    await vault.clear(keepNeverChoices: true);
    expect(storage.items, isEmpty);
    expect(vault.blockedDomains, {'never.com'});
  });

  test('forget deletes one login, matching like save does', () async {
    final vault = make(
      storage: InMemoryVaultStorage([cred('ann@x.com'), cred('bob@x.com')]),
    );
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

  test('clear can keep "Never" choices in one storage step', () async {
    final storage = CountingStorage([cred('a')]);
    final vault = make(storage: storage);
    await vault.block('other.com');
    await vault.clear(keepNeverChoices: true);
    expect(storage.clearCredentialsCalls, 1);
    expect(storage.clearCalls, 0);
    expect(await storage.readAll(), isEmpty);
    expect(vault.blockedDomains, {'other.com'});
    await vault.clear();
    expect(storage.clearCalls, 1);
    expect(vault.blockedDomains, isEmpty);
  });

  test('a reload that started before a save cannot undo it', () async {
    final storage = CountingStorage();
    final vault = make(storage: storage);
    await vault.ensureLoaded();
    final gate = storage.listGate = Completer<void>();
    final stale = vault.reload();
    await vault.save(domain: 'example.com', username: 'a', password: 'b');
    gate.complete();
    await stale;
    expect(vault.credentials, [cred('a')]);
  });

  test('controllers on the same storage see each other\'s changes', () async {
    final storage = InMemoryVaultStorage();
    final a = make(storage: storage);
    final b = make(storage: storage);
    final other = make();
    await b.ensureLoaded();
    await other.ensureLoaded();
    var heard = 0;
    b.addListener(() => heard++);
    await a.save(domain: 'example.com', username: 'a', password: 'b');
    expect(b.credentials, [cred('a')]);
    expect(heard, greaterThan(0));
    expect(other.credentials, isEmpty);
    await a.block('x.com');
    expect(b.blockedDomains, {'x.com'});
  });

  test('controllers on one namespace see each other\'s changes', () async {
    final a = make(storage: const SecureVaultStorage(namespace: 'shop'));
    final b = make(storage: const SecureVaultStorage(namespace: 'shop'));
    final c = make(storage: const SecureVaultStorage(namespace: 'other'));
    await b.ensureLoaded();
    await c.ensureLoaded();
    await a.save(domain: 'example.com', username: 'a', password: 'b');
    expect(b.credentials, [cred('a')]);
    expect(c.credentials, isEmpty);
    b.dispose();
    await a.forget(domain: 'example.com', username: 'a');
    expect(a.credentials, isEmpty);
  });

  test('a damaged login is removed and the list refreshed', () async {
    final vault = make(storage: const SecureVaultStorage());
    await vault.save(domain: 'example.com', username: 'a', password: 'b');
    await vault.save(domain: 'example.com', username: 'c', password: 'd');
    final data = await const FlutterSecureStorage().readAll();
    final damaged = {
      for (final MapEntry(:key, :value) in data.entries)
        key: value.contains('"b"') ? 'junk' : value,
    };
    FlutterSecureStorage.setMockInitialValues(damaged);
    await expectLater(
      vault.unlock(cred('a')),
      throwsA(isA<VaultStorageException>()),
    );
    expect(vault.credentials, [cred('c')]);
    expect(
      await vault.matchesSaved(
        domain: 'example.com',
        username: 'a',
        password: 'b',
      ),
      isNull,
    );
  });

  test('resetCorrupted recovers a damaged vault', () async {
    FlutterSecureStorage.setMockInitialValues({
      'vault_fill.default.index': 'garbage',
    });
    final vault = make(storage: const SecureVaultStorage());
    await expectLater(
      vault.ensureLoaded(),
      throwsA(
        isA<VaultStorageException>().having(
          (e) => e.isCorrupted,
          'isCorrupted',
          isTrue,
        ),
      ),
    );
    await vault.resetCorrupted();
    expect(vault.isLoaded, isTrue);
    await vault.save(domain: 'example.com', username: 'a', password: 'b');
    expect(vault.credentials, [cred('a')]);
  });

  test('dispose is safe twice and later use throws', () async {
    final vault = VaultFillController(storage: InMemoryVaultStorage());
    vault.dispose();
    vault.dispose();
    expect(vault.isDisposed, isTrue);
    expect(vault.ensureLoaded, throwsStateError);
    expect(() => vault.search('a'), throwsStateError);
    await expectLater(
      vault.save(domain: 'a', username: 'b', password: 'c'),
      throwsStateError,
    );
    await expectLater(vault.clear(), throwsStateError);
  });

  test('can be disposed while loading', () async {
    final vault = VaultFillController(storage: InMemoryVaultStorage());
    final loading = vault.ensureLoaded();
    vault.dispose();
    await loading;
  });

  test('two different storages for one controller are refused', () {
    expect(
      () => VaultFillController(
        security: VaultSecurityConfig.custom(adapter: InMemoryVaultStorage()),
        storage: InMemoryVaultStorage(),
      ),
      throwsAssertionError,
    );
    final same = InMemoryVaultStorage();
    final vault = VaultFillController(
      security: VaultSecurityConfig.custom(adapter: same),
      storage: same,
    );
    addTearDown(vault.dispose);
    expect(vault.storage, same);
  });

  test('security settings compare by value', () {
    final adapter = InMemoryVaultStorage();
    expect(
      const VaultSecurityConfig.encrypted(),
      const VaultSecurityConfig.encrypted(namespace: 'default'),
    );
    expect(
      const VaultSecurityConfig.encrypted().hashCode,
      const VaultSecurityConfig.encrypted(namespace: 'default').hashCode,
    );
    expect(
      const VaultSecurityConfig.encrypted(),
      isNot(const VaultSecurityConfig.biometricProtected()),
    );
    expect(
      const VaultSecurityConfig.encrypted(namespace: 'a'),
      isNot(const VaultSecurityConfig.encrypted(namespace: 'b')),
    );
    expect(
      VaultSecurityConfig.custom(adapter: adapter),
      VaultSecurityConfig.custom(adapter: adapter),
    );
    expect(
      VaultSecurityConfig.custom(adapter: adapter),
      isNot(VaultSecurityConfig.custom(adapter: InMemoryVaultStorage())),
    );
    expect(
      const LocalVaultAuthenticator(),
      isNot(const LocalVaultAuthenticator(biometricOnly: true)),
    );
  });
}
