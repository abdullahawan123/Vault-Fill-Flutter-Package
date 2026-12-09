import 'package:flutter_test/flutter_test.dart';
import 'package:vault_fill/vault_fill.dart';

VaultCredential make({
  String domain = 'example.com',
  String username = 'ann@x.com',
  String password = 'pw',
  String? displayName,
  DateTime? lastUsed,
}) => VaultCredential(
  domain: domain,
  username: username,
  password: password,
  displayName: displayName,
  lastUsed: lastUsed,
);

void main() {
  test('ids never collide across the domain and username', () {
    expect(
      make(domain: 'example.com:8080', username: 'bob').id,
      isNot(make(domain: 'example.com', username: '8080:bob').id),
    );
    expect(
      make(domain: 'a.com', username: '","b').id,
      isNot(make(domain: 'a.com","', username: 'b').id),
    );
  });

  test('ids ignore case, spaces and URL parts', () {
    expect(
      make(domain: 'https://www.Example.com/x', username: ' ANN@x.com ').id,
      make().id,
    );
    expect(VaultCredential.idFor('Example.com', 'ANN@X.COM'), make().id);
  });

  test('equality and hashCode use the id only', () {
    final a = make(password: 'one', displayName: 'A');
    final b = make(password: 'two', lastUsed: DateTime(2000));
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect({a, b}, hasLength(1));
    expect(a.contentEquals(b), isFalse);
    expect(a.contentEquals(a.copyWith()), isTrue);
    expect(a, isNot(make(username: 'bob')));
  });

  test('copyWith can clear the display name', () {
    final item = make(displayName: 'Ann');
    expect(item.copyWith().displayName, 'Ann');
    expect(item.copyWith(displayName: 'B').displayName, 'B');
    expect(item.copyWith(clearDisplayName: true).displayName, isNull);
  });

  test('toJson leaves the password out', () {
    final json = make(password: 'S3cr3t').toJson();
    expect(json.containsKey('password'), isFalse);
    expect(json.values.join(), isNot(contains('S3cr3t')));
    expect(VaultCredential.fromJson(json).password, isEmpty);
  });

  test('toJsonWithPassword round trips every field exactly', () {
    final local = make(
      password: 'S3cr3t',
      displayName: 'Ann',
      lastUsed: DateTime(2024, 2, 29, 23, 59, 59, 123, 456),
    );
    final back = VaultCredential.fromJson(local.toJsonWithPassword());
    expect(back.contentEquals(local), isTrue);
    expect(back.lastUsed, local.lastUsed);
    expect(back.createdAt, local.createdAt);

    final utc = make(lastUsed: DateTime.utc(2024, 1, 1, 0, 0, 0, 0, 1));
    final utcBack = VaultCredential.fromJson(utc.toJsonWithPassword());
    expect(utcBack.lastUsed.isAtSameMomentAs(utc.lastUsed), isTrue);
    expect(utcBack.lastUsed.microsecond, 1);
  });

  test('fromJson reads 0.2.0 data with local times', () {
    final item = VaultCredential.fromJson({
      'domain': 'example.com',
      'username': 'a',
      'password': 'p',
      'createdAt': '2024-01-01T10:00:00.000',
      'lastUsed': '2024-01-02T10:00:00.000',
    });
    expect(item.createdAt, DateTime(2024, 1, 1, 10));
    expect(item.password, 'p');
  });

  test('fromJson rejects bad values', () {
    for (final json in <Map<String, Object?>>[
      {'username': 'a'},
      {'domain': 'a'},
      {'domain': 1, 'username': 'a'},
      {'domain': 'a', 'username': 'b', 'password': 3},
      {'domain': 'a', 'username': 'b', 'displayName': 3},
      {'domain': 'a', 'username': 'b', 'lastUsed': 'yesterday'},
      {'domain': 'a', 'username': 'b', 'createdAt': 5},
    ]) {
      expect(() => VaultCredential.fromJson(json), throwsFormatException);
    }
  });

  test('toString never shows the password', () {
    expect(make(password: 'hunter2').toString(), isNot(contains('hunter2')));
  });
}
