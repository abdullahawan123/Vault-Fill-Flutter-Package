import 'dart:convert';

import 'package:flutter/foundation.dart';

/// The text shown in place of a hidden password.
///
/// Its length is fixed, so it gives no hint about the real password.
const String kVaultPasswordMask = '••••••••••••';

/// One saved login.
///
/// Two credentials with the same [domain] and [username] share the same [id].
/// Domain and username are compared without regard to letter case or
/// surrounding spaces.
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

  /// Rebuilds a credential from the map made by [toJson].
  ///
  /// Throws a [FormatException] if a required value is missing or invalid.
  factory VaultCredential.fromJson(Map<String, Object?> json) {
    final domain = json['domain'];
    final username = json['username'];
    final password = json['password'];
    final createdAt = json['createdAt'];
    final lastUsed = json['lastUsed'];
    final displayName = json['displayName'];
    if (domain is! String || username is! String || password is! String) {
      throw const FormatException('Invalid vault credential.');
    }
    return VaultCredential(
      domain: domain,
      username: username,
      password: password,
      displayName: displayName is String ? displayName : null,
      createdAt: createdAt is String ? DateTime.parse(createdAt) : null,
      lastUsed: lastUsed is String ? DateTime.parse(lastUsed) : null,
    );
  }

  /// The normalized site or app this login belongs to, such as `example.com`.
  final String domain;

  /// The email address, username or ID.
  final String username;

  /// The password.
  ///
  /// This is empty for credentials listed by a controller. Call
  /// `VaultFillController.unlock` to get the real password.
  final String password;

  /// An optional friendly name.
  final String? displayName;

  /// When this login was first saved.
  final DateTime createdAt;

  /// When this login was last saved or filled in.
  final DateTime lastUsed;

  /// A stable ID made from [domain] and [username].
  String get id => base64Url.encode(
    utf8.encode(jsonEncode([domain, username.toLowerCase()])),
  );

  /// Returns a copy with an empty [password].
  VaultCredential withoutPassword() => copyWith(password: '');

  /// Returns a copy with some values replaced.
  VaultCredential copyWith({
    String? password,
    String? displayName,
    DateTime? createdAt,
    DateTime? lastUsed,
  }) => VaultCredential(
    domain: domain,
    username: username,
    password: password ?? this.password,
    displayName: displayName ?? this.displayName,
    createdAt: createdAt ?? this.createdAt,
    lastUsed: lastUsed ?? this.lastUsed,
  );

  /// Converts this credential to a JSON map, **including the password**.
  Map<String, Object?> toJson() => {
    'domain': domain,
    'username': username,
    'password': password,
    if (displayName != null) 'displayName': displayName,
    'createdAt': createdAt.toIso8601String(),
    'lastUsed': lastUsed.toIso8601String(),
  };

  /// Cleans up a domain so that equal sites compare as equal.
  ///
  /// `https://www.Example.com/login` becomes `example.com`.
  static String normalizeDomain(String value) {
    var result = value.trim().toLowerCase();
    if (result.contains('://')) {
      final uri = Uri.tryParse(result);
      if (uri != null && uri.host.isNotEmpty) {
        result = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
      }
    }
    if (result.startsWith('www.')) result = result.substring(4);
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is VaultCredential &&
      other.domain == domain &&
      other.username == username &&
      other.password == password &&
      other.displayName == displayName &&
      other.createdAt == createdAt &&
      other.lastUsed == lastUsed;

  @override
  int get hashCode =>
      Object.hash(domain, username, password, displayName, createdAt, lastUsed);

  /// Never includes the password, so it is safe to log.
  @override
  String toString() =>
      'VaultCredential(domain: $domain, username: $username, '
      'password: <hidden>)';
}
