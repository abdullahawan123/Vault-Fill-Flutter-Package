import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_fill/vault_fill.dart';

VaultCredential cred(String user, [String password = 'pw']) =>
    VaultCredential(domain: 'example.com', username: user, password: password);

class SpyStorage extends FlutterSecureStorage {
  SpyStorage();

  final List<String> reads = [];
  final Set<String> failing = {};

  int get passwordReads => reads.where((k) => k.contains('.cred.')).length;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) {
    reads.add(key);
    if (failing.contains(key)) {
      throw PlatformException(code: 'decrypt', message: 'bad key');
    }
    return super.read(key: key);
  }
}

String entryKey(String id, [String namespace = 'default']) =>
    'vault_fill.$namespace.cred.${sha256.convert(utf8.encode(id))}';

Future<Map<String, String>> raw() => const FlutterSecureStorage().readAll();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (name, create) in <(String, VaultStorageAdapter Function())>[
    ('SecureVaultStorage', SecureVaultStorage.new),
    ('InMemoryVaultStorage', InMemoryVaultStorage.new),
  ]) {
    group(name, () {
      test('creates, reads, updates and deletes', () async {
        final storage = create() as VaultFineGrainedStorage;
        expect(await storage.readAll(), isEmpty);
        await storage.write(cred('a', 'one'));
        await storage.write(cred('b'));
        await storage.write(cred('A', 'two'));
        final items = await storage.readAll();
        expect(items, hasLength(2));
        expect(items.firstWhere((i) => i.id == cred('a').id).password, 'two');
        expect((await storage.read(cred('a').id))!.password, 'two');
        expect(await storage.read(cred('zzz').id), isNull);
        expect(
          (await storage.readAllWithoutPasswords()).map((c) => c.password),
          everyElement(isEmpty),
        );
        await storage.delete(cred('a').id);
        await storage.delete(cred('missing').id);
        expect((await storage.readAll()).single.username, 'b');
        await storage.writeBlockedDomains({'x.com'});
        expect(await storage.readBlockedDomains(), {'x.com'});
        await storage.clearCredentials();
        expect(await storage.readAll(), isEmpty);
        expect(await storage.readBlockedDomains(), {'x.com'});
        await storage.write(cred('c'));
        await storage.clear();
        expect(await storage.readAll(), isEmpty);
        expect(await storage.readBlockedDomains(), isEmpty);
      });
    });
  }

  group('SecureVaultStorage layout', () {
    test('key names never show a username or site', () async {
      await const SecureVaultStorage().write(cred('ann@x.com', 'S3cr3t'));
      final data = await raw();
      expect(data.keys, {
        'vault_fill.default.index',
        entryKey(cred('ann@x.com').id),
      });
      expect(data.keys.join(), isNot(contains('ann')));
      expect(data.keys.join(), isNot(contains('example')));
      expect(data['vault_fill.default.index'], isNot(contains('S3cr3t')));
      final index = jsonDecode(data['vault_fill.default.index']!) as Map;
      expect(index['v'], 2);
      final entry = jsonDecode(data[entryKey(cred('ann@x.com').id)]!) as Map;
      expect(entry, {'v': 2, 'id': cred('ann@x.com').id, 'password': 'S3cr3t'});
    });

    test('listing reads no password and reading one reads one', () async {
      final spy = SpyStorage();
      final storage = SecureVaultStorage(storage: spy);
      for (final user in ['a', 'b', 'c']) {
        await storage.write(cred(user));
      }
      spy.reads.clear();
      expect(await storage.readAllWithoutPasswords(), hasLength(3));
      expect(spy.passwordReads, 0);
      expect((await storage.read(cred('b').id))!.password, 'pw');
      expect(spy.passwordReads, 1);
    });

    test('writes at the same time do not lose data', () async {
      await Future.wait([
        for (var i = 0; i < 10; i++)
          const SecureVaultStorage().write(cred('user$i')),
      ]);
      expect(await const SecureVaultStorage().readAll(), hasLength(10));
    });

    test('namespaces are separate, even with dots', () async {
      await const SecureVaultStorage(namespace: 'one').write(cred('a'));
      await const SecureVaultStorage(namespace: 'one.x').write(cred('b'));
      expect(
        await const SecureVaultStorage(namespace: 'two').readAll(),
        isEmpty,
      );
      await const SecureVaultStorage(namespace: 'one').reset();
      expect(
        (await const SecureVaultStorage(namespace: 'one.x').readAll()).single,
        cred('b'),
      );
    });
  });

  group('migration from 0.2', () {
    String legacy(List<Object?> items) => jsonEncode(items);

    test('moves the old blob to one key per login', () async {
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.credentials': legacy([
          {
            'domain': 'https://www.example.com.',
            'username': 'Ann',
            'password': 'old',
            'createdAt': '2020-01-01T00:00:00.000',
            'lastUsed': '2020-01-01T00:00:00.000',
          },
          {
            'domain': 'example.com',
            'username': 'ann',
            'password': 'new',
            'displayName': 'Work',
            'createdAt': '2021-01-01T00:00:00.000',
            'lastUsed': '2021-01-01T00:00:00.000',
          },
          {
            'domain': 'example.com:443',
            'username': 'bob',
            'password': 'b',
            'createdAt': '2021-01-01T00:00:00.000',
            'lastUsed': '2021-01-01T00:00:00.000',
          },
          {'domain': 'bad'},
          'not a map',
          {'domain': 'example.com', 'username': 'empty', 'password': ''},
        ]),
        'vault_fill.default.blocked': jsonEncode(['https://www.Never.com/']),
      });
      const storage = SecureVaultStorage();
      final items = await storage.readAll();
      expect(items, hasLength(2));
      final ann = items.firstWhere((c) => c.username == 'ann');
      expect(ann.password, 'new');
      expect(ann.displayName, 'Work');
      expect(ann.domain, 'example.com');
      expect(
        items.firstWhere((c) => c.username == 'bob').domain,
        'example.com:443',
      );
      expect(await storage.readBlockedDomains(), {'never.com'});

      final data = await raw();
      expect(data.containsKey('vault_fill.default.credentials'), isFalse);
      expect(jsonDecode(data['vault_fill.default.blocked']!), {
        'v': 2,
        'domains': ['never.com'],
      });
      expect(data.keys.where((k) => k.contains('.cred.')), hasLength(2));
    });

    test('runs once and keeps later changes', () async {
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.credentials': legacy([
          cred('a').toJsonWithPassword(),
        ]),
      });
      const storage = SecureVaultStorage();
      await storage.delete(cred('a').id);
      expect(await storage.readAll(), isEmpty);
      expect(await const SecureVaultStorage().readAll(), isEmpty);
    });

    test('an empty vault gets an empty index', () async {
      expect(await const SecureVaultStorage().readAll(), isEmpty);
      final data = await raw();
      expect(jsonDecode(data['vault_fill.default.index']!), {
        'v': 2,
        'items': <Object?>[],
      });
    });

    test('a damaged old blob is reported and kept', () async {
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.credentials': 'secret garbage',
      });
      const storage = SecureVaultStorage();
      await expectLater(
        storage.write(cred('a')),
        throwsA(
          isA<VaultStorageException>()
              .having((e) => e.isCorrupted, 'isCorrupted', isTrue)
              .having((e) => '$e', 'text', isNot(contains('secret'))),
        ),
      );
      expect((await raw())['vault_fill.default.credentials'], 'secret garbage');
    });
  });

  group('damage', () {
    test('a damaged index throws until reset', () async {
      await const SecureVaultStorage().write(cred('a', 'S3cr3t'));
      final data = await raw();
      FlutterSecureStorage.setMockInitialValues({
        ...data,
        'vault_fill.default.index': '{oops',
      });
      const storage = SecureVaultStorage();
      for (final action in <Future<Object?> Function()>[
        storage.readAllWithoutPasswords,
        () => storage.read(cred('a').id),
        () => storage.write(cred('b')),
      ]) {
        await expectLater(
          action(),
          throwsA(
            isA<VaultStorageException>()
                .having((e) => e.isCorrupted, 'isCorrupted', isTrue)
                .having((e) => '$e', 'text', isNot(contains('S3cr3t'))),
          ),
        );
      }
      await storage.reset();
      expect(await raw(), isEmpty);
      await storage.write(cred('c'));
      expect((await storage.readAll()).single, cred('c'));
    });

    test('an index that cannot be decrypted throws until reset', () async {
      final spy = SpyStorage()..failing.add('vault_fill.default.index');
      final storage = SecureVaultStorage(storage: spy);
      await expectLater(
        storage.write(cred('a')),
        throwsA(
          isA<VaultStorageException>().having(
            (e) => e.isCorrupted,
            'isCorrupted',
            isTrue,
          ),
        ),
      );
      spy.failing.clear();
      await storage.reset();
      await storage.write(cred('a'));
      expect(await storage.readAll(), [cred('a')]);
    });

    test('other index shapes are corrupted', () async {
      for (final index in [
        '[]',
        '{"items":[]}',
        '{"v":"2","items":[]}',
        '{"v":2}',
        '{"v":2,"items":[1]}',
        '{"v":2,"items":[{"domain":"a"}]}',
        '{"v":2,"items":[{"domain":"a","username":"b"}]}',
      ]) {
        FlutterSecureStorage.setMockInitialValues({
          'vault_fill.default.index': index,
        });
        await expectLater(
          const SecureVaultStorage().readAllWithoutPasswords(),
          throwsA(
            isA<VaultStorageException>().having(
              (e) => e.isCorrupted,
              'isCorrupted',
              isTrue,
            ),
          ),
          reason: index,
        );
      }
    });

    test('data from a newer version is refused but not corrupted', () async {
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.index': '{"v":3,"items":[]}',
      });
      await expectLater(
        const SecureVaultStorage().readAll(),
        throwsA(
          isA<VaultStorageException>().having(
            (e) => e.isCorrupted,
            'isCorrupted',
            isFalse,
          ),
        ),
      );
    });

    test('one damaged login is removed and the rest stay', () async {
      const storage = SecureVaultStorage();
      await storage.write(cred('a'));
      await storage.write(cred('b'));
      final data = await raw();
      FlutterSecureStorage.setMockInitialValues({
        ...data,
        entryKey(cred('a').id): 'garbage',
      });
      await expectLater(
        storage.read(cred('a').id),
        throwsA(
          isA<VaultStorageException>().having(
            (e) => e.isCorrupted,
            'isCorrupted',
            isFalse,
          ),
        ),
      );
      expect(await storage.readAllWithoutPasswords(), [cred('b')]);
      expect((await storage.read(cred('b').id))!.password, 'pw');
      expect((await raw()).containsKey(entryKey(cred('a').id)), isFalse);
    });

    test('a login that cannot be decrypted is removed', () async {
      final spy = SpyStorage();
      final storage = SecureVaultStorage(storage: spy);
      await storage.write(cred('a'));
      await storage.write(cred('b'));
      spy.failing.add(entryKey(cred('a').id));
      expect(await storage.readAll(), [cred('b')]);
      expect(await storage.readAllWithoutPasswords(), [cred('b')]);
    });

    test('a missing password entry drops the login quietly', () async {
      const storage = SecureVaultStorage();
      await storage.write(cred('a'));
      await const FlutterSecureStorage().delete(key: entryKey(cred('a').id));
      expect(await storage.read(cred('a').id), isNull);
      expect(await storage.readAllWithoutPasswords(), isEmpty);
    });

    test('a damaged "Never" list is treated as empty', () async {
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.blocked': '{nope',
      });
      expect(await const SecureVaultStorage().readBlockedDomains(), isEmpty);
    });

    test('duplicate index rows keep the newest and drop the rest', () async {
      final older = cred('a', 'old').copyWith(lastUsed: DateTime(2020));
      final newer = cred('A', 'new').copyWith(lastUsed: DateTime(2021));
      FlutterSecureStorage.setMockInitialValues({
        'vault_fill.default.index': jsonEncode({
          'v': 2,
          'items': [
            {'id': 'old-id', ...older.toJson()},
            {'id': 'new-id', ...newer.toJson()},
          ],
        }),
        entryKey('old-id'): jsonEncode({
          'v': 2,
          'id': 'old-id',
          'password': 'old',
        }),
        entryKey('new-id'): jsonEncode({
          'v': 2,
          'id': 'new-id',
          'password': 'new',
        }),
      });
      const storage = SecureVaultStorage();
      final items = await storage.readAll();
      expect(items.single.password, 'new');
      final data = await raw();
      expect(data.containsKey(entryKey('old-id')), isFalse);
      expect(data.containsKey(entryKey('new-id')), isFalse);
      expect(data.containsKey(entryKey(cred('a').id)), isTrue);
    });
  });
}
