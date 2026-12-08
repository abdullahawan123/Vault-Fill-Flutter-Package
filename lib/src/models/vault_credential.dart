import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'domain.dart';

/// The text shown in place of a hidden password.
///
/// Its length is fixed, so it gives no hint about the real password.
const String kVaultPasswordMask = '••••••••••••';

/// One saved login.
///
/// Two credentials with the same [domain] and [username] share the same [id]
/// and are equal. Domain and username are compared without regard to letter
/// case or surrounding spaces. Use [contentEquals] to compare every field.
@immutable
class VaultCredential {
  /// Creates a credential. [lastUsed] and [createdAt] default to now.
  VaultCredential({
    required String domain,
    required String username,
    required this.password,
    this.displayName,
    DateTime? createdAt,
    DateTime? lastUsed,
  }) : domain = normalizeDomain(domain),
       username = username.trim(),
       createdAt = createdAt ?? DateTime.now(),
       lastUsed = lastUsed ?? DateTime.now();

  /// Rebuilds a credential from the map made by [toJson] or
  /// [toJsonWithPassword].
  ///
  /// The password is empty when the map has none. Throws a [FormatException]
  /// if the domain or username is missing, or a value has the wrong type.
  factory VaultCredential.fromJson(Map<String, Object?> json) {
    final domain = json['domain'];
    final username = json['username'];
    final password = json['password'] ?? '';
    final displayName = json['displayName'];
    if (domain is! String ||
        username is! String ||
        password is! String ||
        (displayName != null && displayName is! String)) {
      throw const FormatException('Invalid vault credential.');
    }
    return VaultCredential(
      domain: domain,
      username: username,
      password: password,
      displayName: displayName as String?,
      createdAt: _readTime(json['createdAt']),
      lastUsed: _readTime(json['lastUsed']),
    );
  }

  /// The normalized site or app this login belongs to, such as `example.com`.
  final String domain;

  /// The email address, username or ID.
  final String username;

  /// The password.
  ///
  /// This is empty for credentials listed by a controller or returned from
  /// a save. Call `VaultFillController.unlock` to get the real password.
  final String password;

  /// An optional friendly name.
  final String? displayName;

  /// When this login was first saved.
  final DateTime createdAt;

  /// When this login was last saved or filled in.
  final DateTime lastUsed;

  /// A stable ID made from [domain] and [username].
  ///
  /// It is the base64url form of the JSON list `[domain, username]`, with the
  /// username lowercased, so different logins never share an ID.
  String get id => idFor(domain, username);

  /// Returns the [id] that a login for [domain] and [username] would have.
  static String idFor(String domain, String username) => base64Url.encode(
    utf8.encode(
      jsonEncode([normalizeDomain(domain), username.trim().toLowerCase()]),
    ),
  );

  /// Returns a copy with an empty [password].
  VaultCredential withoutPassword() => copyWith(password: '');

  /// Returns a copy with some values replaced.
  ///
  /// Set [clearDisplayName] to remove the [displayName].
  VaultCredential copyWith({
    String? password,
    String? displayName,
    bool clearDisplayName = false,
    DateTime? createdAt,
    DateTime? lastUsed,
  }) => VaultCredential(
    domain: domain,
    username: username,
    password: password ?? this.password,
    displayName: clearDisplayName ? null : displayName ?? this.displayName,
    createdAt: createdAt ?? this.createdAt,
    lastUsed: lastUsed ?? this.lastUsed,
  );

  /// Converts this credential to a JSON map **without** the password.
  ///
  /// Safe to log, cache or send. Times are stored in UTC with microseconds.
  Map<String, Object?> toJson() => {
    'domain': domain,
    'username': username,
    if (displayName != null) 'displayName': displayName,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'lastUsed': lastUsed.toUtc().toIso8601String(),
  };

  /// Converts this credential to a JSON map, **including the password**.
  ///
  /// Only storage should use this.
  Map<String, Object?> toJsonWithPassword() => {
    ...toJson(),
    'password': password,
  };

  /// Whether every field, including the password and times, is the same.
  bool contentEquals(VaultCredential other) =>
      domain == other.domain &&
      username == other.username &&
      password == other.password &&
      displayName == other.displayName &&
      createdAt.isAtSameMomentAs(other.createdAt) &&
      lastUsed.isAtSameMomentAs(other.lastUsed);

  /// Cleans up a domain so that equal sites compare as equal.
  ///
  /// - The scheme, user name and password, path, query and fragment are
  ///   removed: `https://user:pw@www.Example.com/login?x#y` becomes
  ///   `example.com`.
  /// - Letters are lowercased, and a leading `www.` and trailing dots are
  ///   removed.
  /// - A default port is removed when the scheme says it is the default: 80
  ///   for `http` and 443 for `https`. Other ports, and any port given
  ///   without a scheme, are kept: `localhost:8080`.
  /// - International names are kept in Unicode form. `xn--bcher-kva.de` and
  ///   `https://b%C3%BCcher.de` both become `bücher.de`.
  /// - Subdomains are kept, so `m.example.com` and `example.com` are
  ///   separate sites.
  /// - App IDs such as `com.example.app` are kept as they are.
  ///
  /// Returns an empty string when nothing usable is left, such as for
  /// `https://` or whitespace.
  static String normalizeDomain(String value) => normalizeVaultDomain(value);

  static DateTime? _readTime(Object? value) {
    if (value == null) return null;
    if (value is! String) throw const FormatException('Invalid vault time.');
    final parsed = DateTime.tryParse(value);
    if (parsed == null) throw const FormatException('Invalid vault time.');
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  /// Equal when the [id]s are equal.
  @override
  bool operator ==(Object other) => other is VaultCredential && other.id == id;

  @override
  int get hashCode => id.hashCode;

  /// Never includes the password, so it is safe to log.
  @override
  String toString() =>
      'VaultCredential(domain: $domain, username: $username, '
      'password: <hidden>)';
}
