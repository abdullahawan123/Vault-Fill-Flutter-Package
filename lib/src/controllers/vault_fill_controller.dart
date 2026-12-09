import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/domain.dart';
import '../models/vault_config.dart';
import '../models/vault_credential.dart';
import '../security/vault_authenticator.dart';
import '../storage/secure_vault_storage.dart';
import '../storage/storage_ops.dart';
import '../storage/vault_storage_adapter.dart';

/// Loads, saves, searches and unlocks logins.
///
/// Listeners are called when the list of logins changes. The list never holds
/// passwords; use [unlock] or [reveal] to get one.
///
/// Controllers that share storage (the same [SecureVaultStorage] namespace,
/// or the same adapter object) see each other's changes. This works within
/// one isolate. A background isolate, such as one started by WorkManager or
/// a push message handler, has its own controllers; call [reload] when you
/// return from one.
class VaultFillController extends ChangeNotifier {
  /// Creates a controller.
  ///
  /// [storage] replaces the storage that [security] would create, which is
  /// handy in tests. When [security] is `VaultSecurityConfig.custom`, leave
  /// [storage] out or pass the same adapter.
  VaultFillController({
    this.security = const VaultSecurityConfig.encrypted(),
    VaultStorageAdapter? storage,
  }) : assert(
         storage == null ||
             security.adapter == null ||
             identical(storage, security.adapter),
         'Pass the storage either as VaultSecurityConfig.custom(adapter:) or '
         'as VaultFillController(storage:), not two different ones.',
       ),
       storage = storage ?? security.createStorage() {
    _peers.putIfAbsent(_peerKey, () => {}).add(this);
  }

  static final Map<Object, Set<VaultFillController>> _peers = {};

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

  Object get _peerKey => switch (storage) {
    final SecureVaultStorage secure => (SecureVaultStorage, secure.namespace),
    final other => other,
  };

  /// Every saved login, newest use first, without passwords.
  List<VaultCredential> get credentials => _credentials;

  /// The domains for which the user chose "Never".
  Set<String> get blockedDomains => _blocked;

  /// Whether the saved logins have been loaded.
  bool get isLoaded => _loaded;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// The result of the latest check made by [unlock] or [reveal].
  VaultAuthResult? get lastAuthResult => _lastAuthResult;

  void _ensureOpen() {
    if (_disposed) {
      throw StateError(
        'This VaultFillController was disposed. Create a new one, or use '
        'VaultFill.controller.',
      );
    }
  }

  /// Loads saved logins unless they are already loaded.
  ///
  /// Calls made at the same time share one load.
  Future<void> ensureLoaded() async {
    _ensureOpen();
    if (_loaded) return;
    await (_loading ??= reload().whenComplete(() => _loading = null));
  }

  /// Loads saved logins again. If loads overlap, only the newest one is kept.
  Future<void> reload() async {
    _ensureOpen();
    final number = ++_loadNumber;
    final items = await readListOf(storage);
    final blocked = await storage.readBlockedDomains();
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
  ///
  /// This searches the logins already loaded, so await [ensureLoaded] first.
  List<VaultCredential> search(String domain, [String query = '']) {
    _ensureOpen();
    assert(
      _loaded,
      'VaultFillController.search() was called before the logins were '
      'loaded. Await ensureLoaded() first.',
    );
    final site = VaultCredential.normalizeDomain(domain);
    final text = query.trim().toLowerCase();
    return [
      for (final item in _credentials)
        if (item.domain == site && item.username.toLowerCase().contains(text))
          item,
    ];
  }

  /// Saves a login and returns it without its password.
  ///
  /// If this domain and username are already saved, the password and last
  /// use time are updated and the first save time is kept. A [displayName]
  /// replaces the saved one; null keeps it.
  ///
  /// Throws an [ArgumentError] if the domain, username or password is empty.
  Future<VaultCredential> save({
    required String domain,
    required String username,
    required String password,
    String? displayName,
  }) async {
    _ensureOpen();
    checkVaultLogin(domain: domain, username: username, password: password);
    final fresh = VaultCredential(
      domain: domain,
      username: username,
      password: password,
      displayName: displayName,
    );
    final old = await _findListed(fresh.id);
    final saved = fresh.copyWith(
      createdAt: old?.createdAt,
      displayName: displayName ?? old?.displayName,
    );
    await storage.write(saved);
    await _changed();
    return saved.withoutPassword();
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
    _ensureOpen();
    final id = VaultCredential.idFor(domain, username);
    if (await _findListed(id) == null) return null;
    try {
      final found = await readOneOf(storage, id);
      return found == null ? null : found.password == password;
    } on VaultStorageException catch (error) {
      if (error.isCorrupted) rethrow;
      await reload();
      return null;
    }
  }

  /// Whether saved logins can be filled in on this device.
  ///
  /// False only when a check is needed before filling and the authenticator
  /// implements [VaultAvailabilityCheck] and says it cannot run.
  Future<bool> canFill() async {
    _ensureOpen();
    if (!security.authenticateOnFill) return true;
    final authenticator = security.authenticator;
    if (authenticator is! VaultAvailabilityCheck) return true;
    try {
      return await (authenticator as VaultAvailabilityCheck).canAuthenticate();
    } on Object {
      return false;
    }
  }

  /// Returns [credential] with its password, ready to be filled in.
  ///
  /// Asks for a check first if the settings require it, showing [reason]
  /// unless [VaultSecurityConfig.authenticationReason] is set. Returns null
  /// if the check does not pass or the login no longer exists. Only this
  /// login's password is read.
  Future<VaultCredential?> unlock(
    VaultCredential credential, {
    String? reason,
  }) => _open(credential, security.authenticateOnFill, reason);

  /// Returns [credential] with its password, ready to be shown on screen.
  ///
  /// Works like [unlock], but uses
  /// [VaultSecurityConfig.authenticateOnReveal].
  Future<VaultCredential?> reveal(
    VaultCredential credential, {
    String? reason,
  }) => _open(credential, security.authenticateOnReveal, reason);

  Future<VaultCredential?> _open(
    VaultCredential credential,
    bool authenticate,
    String? reason,
  ) async {
    _ensureOpen();
    _lastAuthResult = null;
    if (authenticate) {
      final VaultAuthResult result;
      try {
        result = await security.authenticator.authenticate(
          security.reasonOr(reason),
        );
      } on Object {
        _lastAuthResult = VaultAuthResult.unavailable;
        return null;
      }
      _lastAuthResult = result;
      if (result != VaultAuthResult.success || _disposed) return null;
    }
    try {
      return await readOneOf(storage, credential.id);
    } on VaultStorageException {
      if (!_disposed) await reload();
      rethrow;
    }
  }

  /// Sets the last use time of [credential] to now.
  Future<void> markUsed(VaultCredential credential) async {
    _ensureOpen();
    final stored = await readOneOf(storage, credential.id);
    if (stored == null) return;
    await storage.write(stored.copyWith(lastUsed: DateTime.now()));
    await _changed();
  }

  /// Deletes the saved login for [domain] and [username], if there is one.
  ///
  /// Returns whether a login was deleted. Use it when one person signs out of
  /// a shared device, or when a saved password stops working.
  Future<bool> forget({
    required String domain,
    required String username,
  }) async {
    _ensureOpen();
    final id = VaultCredential.idFor(domain, username);
    if (await _findListed(id) == null) return false;
    await storage.delete(id);
    await _changed();
    return true;
  }

  /// Deletes [credential].
  Future<void> delete(VaultCredential credential) async {
    _ensureOpen();
    await storage.delete(credential.id);
    await _changed();
  }

  /// Whether the user chose "Never" for [domain].
  Future<bool> isBlocked(String domain) async {
    _ensureOpen();
    return (await storage.readBlockedDomains()).contains(
      VaultCredential.normalizeDomain(domain),
    );
  }

  /// Stops save prompts for [domain].
  ///
  /// Throws an [ArgumentError] if [domain] does not name a site or app.
  Future<void> block(String domain) async {
    _ensureOpen();
    final site = VaultCredential.normalizeDomain(domain);
    if (site.isEmpty) {
      throw ArgumentError.value(domain, 'domain', 'must name a site or app');
    }
    await storage.writeBlockedDomains({
      ...await storage.readBlockedDomains(),
      site,
    });
    await _changed();
  }

  /// Allows save prompts for [domain] again.
  Future<void> unblock(String domain) async {
    _ensureOpen();
    final domains = await storage.readBlockedDomains();
    if (!domains.remove(VaultCredential.normalizeDomain(domain))) return;
    await storage.writeBlockedDomains(domains);
    await _changed();
  }

  /// Deletes every saved login.
  ///
  /// The user's "Never" choices are deleted too, unless [keepNeverChoices] is
  /// true. Keeping them happens in one storage step, so nothing is lost if
  /// the app stops halfway.
  Future<void> clear({bool keepNeverChoices = false}) async {
    _ensureOpen();
    if (keepNeverChoices) {
      await clearCredentialsOf(storage);
    } else {
      await storage.clear();
    }
    await _changed();
  }

  /// Deletes all of this vault's data, even when it cannot be read.
  ///
  /// Use it after a [VaultStorageException] whose
  /// [VaultStorageException.isCorrupted] is true.
  Future<void> resetCorrupted() async {
    _ensureOpen();
    await resetStorage(storage);
    await _changed();
  }

  Future<VaultCredential?> _findListed(String id) async {
    for (final item in await readListOf(storage)) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<void> _changed() async {
    if (_disposed) return;
    await reload();
    for (final peer in [...?_peers[_peerKey]]) {
      if (identical(peer, this) || peer._disposed || !peer._loaded) continue;
      try {
        await peer.reload();
      } on Object catch (error, stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'vault_fill',
            context: ErrorDescription('while updating another vault'),
          ),
        );
      }
    }
  }

  /// Stops this controller. Calling it again does nothing. Other methods
  /// throw a [StateError] afterwards.
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final peers = _peers[_peerKey];
    peers?.remove(this);
    if (peers != null && peers.isEmpty) _peers.remove(_peerKey);
    super.dispose();
  }
}
