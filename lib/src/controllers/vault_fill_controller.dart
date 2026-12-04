import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/vault_config.dart';
import '../models/vault_credential.dart';
import '../security/vault_authenticator.dart';
import '../storage/vault_storage_adapter.dart';

/// Loads, saves, searches and unlocks logins.
///
/// Listeners are called when the list of logins changes. The list never holds
/// passwords; use [unlock] or [reveal] to get one.
class VaultFillController extends ChangeNotifier {
  /// Creates a controller.
  VaultFillController({
    this.security = const VaultSecurityConfig.encrypted(),
    VaultStorageAdapter? storage,
  }) : storage = storage ?? security.createStorage();

  /// The storage and security settings.
  final VaultSecurityConfig security;

  /// Where logins are kept.
  final VaultStorageAdapter storage;

  List<VaultCredential> _credentials = const [];
  Set<String> _blocked = const {};
  Future<void>? _loading;
  bool _loaded = false;
  bool _disposed = false;
  int _loadNumber = 0;
  VaultAuthResult? _lastAuthResult;

  /// Every saved login, newest use first, without passwords.
  List<VaultCredential> get credentials => _credentials;

  /// The domains for which the user chose "Never".
  Set<String> get blockedDomains => _blocked;

  /// Whether the saved logins have been loaded.
  bool get isLoaded => _loaded;

  /// The result of the latest check made by [unlock] or [reveal].
  VaultAuthResult? get lastAuthResult => _lastAuthResult;

  /// Loads saved logins unless they are already loaded.
  Future<void> ensureLoaded() async {
    if (_loaded) return;
    await (_loading ??= reload().whenComplete(() => _loading = null));
  }

  /// Loads saved logins again.
  Future<void> reload() async {
    final number = ++_loadNumber;
    final items = await storage.readAll();
    final blocked = await storage.readBlockedDomains();
    // A newer reload has fresher data, so drop this one.
    if (_disposed || number != _loadNumber) return;
    items.sort((a, b) => b.lastUsed.compareTo(a.lastUsed));
    _credentials = List.unmodifiable([
      for (final item in items) item.withoutPassword(),
    ]);
    _blocked = Set.unmodifiable(blocked);
    _loaded = true;
    notifyListeners();
  }

  /// Returns the logins for [domain] whose username contains [query].
  List<VaultCredential> search(String domain, [String query = '']) {
    final site = VaultCredential.normalizeDomain(domain);
    final text = query.trim().toLowerCase();
    return [
      for (final item in _credentials)
        if (item.domain == site && item.username.toLowerCase().contains(text))
          item,
    ];
  }

  /// Saves a login.
  ///
  /// If this domain and username are already saved, their password and last
  /// use time are updated instead.
  Future<VaultCredential> save({
    required String domain,
    required String username,
    required String password,
    String? displayName,
  }) async {
    if (VaultCredential.normalizeDomain(domain).isEmpty) {
      throw ArgumentError.value(domain, 'domain', 'must not be empty');
    }
    if (username.trim().isEmpty) {
      throw ArgumentError.value(username, 'username', 'must not be empty');
    }
    if (password.isEmpty) {
      // The value is left out so that it never reaches a log.
      throw ArgumentError('The password must not be empty.');
    }
    final fresh = VaultCredential(
      domain: domain,
      username: username,
      password: password,
      displayName: displayName,
    );
    final old = await _find(fresh.id);
    final saved = fresh.copyWith(
      createdAt: old?.createdAt,
      displayName: displayName ?? old?.displayName,
    );
    await storage.write(saved);
    await reload();
    return saved;
  }

  /// Reads the saved password for [domain] and [username] and compares it
  /// with [password].
  ///
  /// Returns null if the login is not saved.
  Future<bool?> matchesSaved({
    required String domain,
    required String username,
    required String password,
  }) async {
    final wanted = VaultCredential(
      domain: domain,
      username: username,
      password: '',
    );
    final found = await _find(wanted.id);
    return found == null ? null : found.password == password;
  }

  /// Returns [credential] with its password, ready to be filled in.
  ///
  /// Asks for a biometric check first if the settings require it. Returns
  /// null if the check does not pass or the login no longer exists.
  Future<VaultCredential?> unlock(VaultCredential credential) =>
      _open(credential, security.authenticateOnFill);

  /// Returns [credential] with its password, ready to be shown on screen.
  ///
  /// Asks for a biometric check first if the settings require it. Returns
  /// null if the check does not pass or the login no longer exists.
  Future<VaultCredential?> reveal(VaultCredential credential) =>
      _open(credential, security.authenticateOnReveal);

  Future<VaultCredential?> _open(
    VaultCredential credential,
    bool authenticate,
  ) async {
    _lastAuthResult = null;
    if (authenticate) {
      final result = await security.authenticator.authenticate(
        security.authenticationReason,
      );
      _lastAuthResult = result;
      if (result != VaultAuthResult.success) return null;
    }
    return _find(credential.id);
  }

  /// Sets the last use time of [credential] to now.
  Future<void> markUsed(VaultCredential credential) async {
    final stored = await _find(credential.id);
    if (stored == null) return;
    await storage.write(stored.copyWith(lastUsed: DateTime.now()));
    await reload();
  }

  /// Deletes the saved login for [domain] and [username], if there is one.
  ///
  /// Returns whether a login was deleted. Use it when one person signs out of
  /// a shared device, or when a saved password stops working.
  Future<bool> forget({
    required String domain,
    required String username,
  }) async {
    final target = VaultCredential(
      domain: domain,
      username: username,
      password: '',
    );
    if (await _find(target.id) == null) return false;
    await delete(target);
    return true;
  }

  /// Deletes [credential].
  Future<void> delete(VaultCredential credential) async {
    await storage.delete(credential.id);
    await reload();
  }

  /// Whether the user chose "Never" for [domain].
  Future<bool> isBlocked(String domain) async =>
      (await storage.readBlockedDomains()).contains(
        VaultCredential.normalizeDomain(domain),
      );

  /// Stops save prompts for [domain].
  Future<void> block(String domain) async {
    await storage.writeBlockedDomains({
      ...await storage.readBlockedDomains(),
      VaultCredential.normalizeDomain(domain),
    });
    await reload();
  }

  /// Allows save prompts for [domain] again.
  Future<void> unblock(String domain) async {
    final domains = await storage.readBlockedDomains();
    domains.remove(VaultCredential.normalizeDomain(domain));
    await storage.writeBlockedDomains(domains);
    await reload();
  }

  /// Deletes every saved login.
  ///
  /// The user's "Never" choices are deleted too, unless [keepNeverChoices] is
  /// true.
  Future<void> clear({bool keepNeverChoices = false}) async {
    final blocked = keepNeverChoices
        ? await storage.readBlockedDomains()
        : const <String>{};
    await storage.clear();
    if (blocked.isNotEmpty) await storage.writeBlockedDomains(blocked);
    await reload();
  }

  Future<VaultCredential?> _find(String id) async {
    for (final item in await storage.readAll()) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
