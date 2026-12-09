import 'package:flutter_test/flutter_test.dart';
import 'package:vault_fill/vault_fill.dart';

void main() {
  const cases = <(String, String)>[
    ('https://www.Example.com/login', 'example.com'),
    ('https://www.Example.com/login?x=1', 'example.com'),
    (' Example.COM ', 'example.com'),
    ('example.com.', 'example.com'),
    ('https://example.com../a', 'example.com'),
    ('https://example.com:443', 'example.com'),
    ('http://example.com:80', 'example.com'),
    ('example.com:443', 'example.com:443'),
    ('example.com:80', 'example.com:80'),
    ('http://example.com:443', 'example.com:443'),
    ('https://example.com:80', 'example.com:80'),
    ('https://example.com:8443', 'example.com:8443'),
    ('http://localhost:8080/a', 'localhost:8080'),
    ('localhost:08080', 'localhost:8080'),
    ('example.com:', 'example.com'),
    ('https://user:pw@example.com', 'example.com'),
    ('user:pw@example.com/path', 'example.com'),
    ('a@b@example.com', 'example.com'),
    ('example.com/login?x=1#f', 'example.com'),
    ('example.com?x=1', 'example.com'),
    ('example.com#f', 'example.com'),
    (r'example.com\path', 'example.com'),
    ('https://bücher.de', 'bücher.de'),
    ('https://BÜCHER.de', 'bücher.de'),
    ('https://xn--bcher-kva.de', 'bücher.de'),
    ('XN--BCHER-KVA.DE', 'bücher.de'),
    ('https://b%C3%BCcher.de', 'bücher.de'),
    ('xn--invalid!.de', 'xn--invalid!.de'),
    ('m.example.com', 'm.example.com'),
    ('login.example.com', 'login.example.com'),
    ('com.example.app', 'com.example.app'),
    ('http://[::1]:8080/x', '[::1]:8080'),
    ('https://[::1]', '[::1]'),
    ('', ''),
    ('   ', ''),
    ('https://', ''),
    ('https:///path', ''),
    ('user@', ''),
    ('www.', ''),
    ('.', ''),
    ('[', ''),
    ('https://%zz', ''),
  ];

  for (final (input, expected) in cases) {
    test('"$input" becomes "$expected"', () {
      expect(VaultCredential.normalizeDomain(input), expected);
    });
  }

  test('is stable when applied twice', () {
    for (final (input, _) in cases) {
      final once = VaultCredential.normalizeDomain(input);
      expect(VaultCredential.normalizeDomain(once), once, reason: input);
    }
  });

  test('user info never reaches the stored domain', () {
    final item = VaultCredential(
      domain: 'https://admin:hunter2@example.com',
      username: 'a',
      password: 'b',
    );
    expect(item.domain, 'example.com');
    expect(item.toString(), isNot(contains('hunter2')));
  });
}
