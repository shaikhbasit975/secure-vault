import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/security/auth_service.dart';
import '../core/security/crypto_service.dart';
import '../core/security/secure_store.dart';
import '../core/security/vault_session.dart';
import '../models/cloud_settings.dart';
import '../services/cloud_storage.dart';
import '../services/cloud_sync_service.dart';
import '../services/google_account_service.dart';

/// Everything about the optional Google account: connection, encrypted
/// backup, restore, and PIN recovery. Nothing here runs unless the user
/// connects an account.
class CloudController extends ChangeNotifier {
  CloudController({
    required SecureStore store,
    required GoogleAccount google,
    required CloudSyncService sync,
    required AuthService auth,
    required VaultSession session,
    this.autoBackupDelay = const Duration(seconds: 20),
  })  : _store = store,
        _google = google,
        _sync = sync,
        _auth = auth,
        _session = session;

  static const _key = 'vault.cloud';
  final SecureStore _store;
  final GoogleAccount _google;
  final CloudSyncService _sync;
  final AuthService _auth;
  final VaultSession _session;
  final Duration autoBackupDelay;

  CloudSettings _settings = const CloudSettings();
  bool _busy = false;
  String? _progress;
  String? _lastError;
  Timer? _autoTimer;
  bool _disposed = false;

  CloudSettings get settings => _settings;
  bool get connected => _settings.connected;
  String? get email => _settings.email;
  bool get recoveryEnabled => _settings.recoveryEnabled;
  bool get busy => _busy;
  String? get progress => _progress;
  String? get lastError => _lastError;

  Future<void> load() async {
    try {
      final raw = await _store.read(_key);
      _settings = raw == null
          ? const CloudSettings()
          : CloudSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      _settings = const CloudSettings();
    }
    notifyListeners();
  }

  Future<void> _save(CloudSettings next) async {
    _settings = next;
    notifyListeners();
    await _store.write(_key, jsonEncode(next.toJson()));
  }

  void _setBusy(bool value, [String? progress]) {
    _busy = value;
    _progress = value ? progress : null;
    notifyListeners();
  }

  String _message(Object error) =>
      error is CloudException ? error.message : 'Something went wrong. Please try again.';

  // ---- connect / disconnect -----------------------------------------------

  /// Returns an error message, or null (also when the user cancelled).
  Future<String?> connect() async {
    _lastError = null;
    _setBusy(true, 'Connecting\u2026');
    try {
      final email = await _google.signIn();
      if (email == null) return null;
      await _save(_settings.copyWith(email: email));
      return null;
    } catch (e) {
      return _lastError = _message(e);
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> disconnect({required bool deleteCloudData}) async {
    _autoTimer?.cancel();
    _setBusy(true, 'Disconnecting\u2026');
    String? warning;
    try {
      if (deleteCloudData) {
        try {
          await _sync.deleteAllRemote();
        } catch (e) {
          warning = 'Could not delete the cloud copy: ${_message(e)}';
        }
      } else if (_settings.recoveryEnabled) {
        try {
          await _sync.deleteRecoveryKey();
        } catch (_) {}
      }
      await _auth.clearRecovery();
      await _google.disconnect();
      await _save(const CloudSettings());
      return warning;
    } catch (e) {
      return _message(e);
    } finally {
      _setBusy(false);
    }
  }

  /// Troubleshooting: checks sign-in and access to the Drive app folder.
  Future<String> testDriveAccess() async {
    try {
      final email = await _google.signInSilently();
      if (email == null) {
        return 'FAILED: not signed in to Google. Connect the account first.';
      }
      final count = await _sync.ping();
      return 'OK: signed in as $email, Google Drive reachable '
          '($count file${count == 1 ? '' : 's'} in the app folder).';
    } catch (e) {
      return 'FAILED: ${_message(e)}';
    }
  }

  // ---- protection (backup passphrase + PIN recovery) -----------------------

  /// Sets the backup passphrase, enables PIN recovery and makes the first
  /// backup. Requires the vault to be unlocked.
  Future<String?> enableProtection(String passphrase) async {
    final email = _settings.email;
    if (email == null) return 'Connect a Google account first.';
    if (!_session.isUnlocked) return 'Unlock the vault first.';
    _lastError = null;
    _setBusy(true, 'Setting up\u2026');
    Uint8List? recoveryKey;
    try {
      final dek = _session.key;
      await _sync.uploadKeyfile(dek, passphrase);
      recoveryKey = await _auth.createRecovery(dek);
      try {
        await _sync.uploadRecoveryKey(email, recoveryKey);
      } catch (_) {
        await _auth.clearRecovery();
        rethrow;
      }
      await _save(_settings.copyWith(protectionReady: true, recoveryEnabled: true));
      _progress = 'Backing up\u2026';
      notifyListeners();
      await _sync.backup(onProgress: (d, t) => _progressText('Backing up', d, t));
      await _save(_settings.copyWith(lastBackupMs: DateTime.now().millisecondsSinceEpoch));
      return null;
    } catch (e) {
      return _lastError = _message(e);
    } finally {
      if (recoveryKey != null) CryptoService.wipe(recoveryKey);
      _setBusy(false);
    }
  }

  void _progressText(String label, int done, int total) {
    _progress = '$label $done/$total';
    notifyListeners();
  }

  /// Turns PIN recovery back on (backup passphrase already exists).
  Future<String?> enableRecovery() async {
    final email = _settings.email;
    if (email == null) return 'Connect a Google account first.';
    if (!_session.isUnlocked) return 'Unlock the vault first.';
    _setBusy(true, 'Turning on\u2026');
    Uint8List? recoveryKey;
    try {
      recoveryKey = await _auth.createRecovery(_session.key);
      try {
        await _sync.uploadRecoveryKey(email, recoveryKey);
      } catch (_) {
        await _auth.clearRecovery();
        rethrow;
      }
      await _save(_settings.copyWith(recoveryEnabled: true));
      return null;
    } catch (e) {
      return _lastError = _message(e);
    } finally {
      if (recoveryKey != null) CryptoService.wipe(recoveryKey);
      _setBusy(false);
    }
  }

  Future<String?> disableRecovery() async {
    _setBusy(true, 'Turning off\u2026');
    try {
      await _sync.deleteRecoveryKey();
      await _auth.clearRecovery();
      await _save(_settings.copyWith(recoveryEnabled: false));
      return null;
    } catch (e) {
      return _lastError = _message(e);
    } finally {
      _setBusy(false);
    }
  }

  // ---- backup ----------------------------------------------------------------

  Future<String?> backupNow() async {
    if (!_settings.connected || !_settings.protectionReady) {
      return 'Set up Google backup first.';
    }
    if (_busy) return null;
    _lastError = null;
    _setBusy(true, 'Backing up\u2026');
    try {
      await _google.signInSilently();
      await _sync.backup(onProgress: (d, t) => _progressText('Backing up', d, t));
      await _save(_settings.copyWith(lastBackupMs: DateTime.now().millisecondsSinceEpoch));
      return null;
    } catch (e) {
      return _lastError = _message(e);
    } finally {
      _setBusy(false);
    }
  }

  Future<void> setAutoBackup(bool value) async {
    await _save(_settings.copyWith(autoBackup: value));
    if (value) requestAutoBackup();
  }

  /// Called after any data change; backs up shortly afterwards if enabled.
  void requestAutoBackup() {
    if (!_settings.autoBackup || !_settings.connected || !_settings.protectionReady) {
      return;
    }
    _autoTimer?.cancel();
    _autoTimer = Timer(autoBackupDelay, () {
      if (!_disposed) unawaited(backupNow());
    });
  }

  // ---- forgot PIN: reset with Google ---------------------------------------

  /// Asks the user to sign in to the connected Google account and returns the
  /// vault key. The caller then asks for a new PIN. Throws [CloudException].
  Future<Uint8List> recoverVaultKey() async {
    final expected = _settings.email;
    if (expected == null || !_settings.recoveryEnabled) {
      throw const CloudException('PIN recovery with Google is not set up.');
    }
    final email = await _google.signIn();
    if (email == null) throw const CloudException('Sign-in was cancelled.');
    if (email.toLowerCase() != expected.toLowerCase()) {
      await _google.signOut();
      throw CloudException('Please sign in with $expected.');
    }
    final recoveryKey = await _sync.fetchRecoveryKey(email);
    try {
      final dek = await _auth.recoverDek(recoveryKey);
      if (dek == null) {
        throw const CloudException(
          'The recovery data on this phone is missing or does not match.',
        );
      }
      return dek;
    } finally {
      CryptoService.wipe(recoveryKey);
    }
  }

  // ---- restore on a new phone ----------------------------------------------

  /// Signs in and checks that a backup exists. Returns the e-mail.
  Future<String> signInForRestore() async {
    final email = await _google.signIn();
    if (email == null) throw const CloudException('Sign-in was cancelled.');
    if (!await _sync.hasBackup()) {
      await _google.signOut();
      throw CloudException('No backup was found in $email.');
    }
    return email;
  }

  Future<Uint8List> openBackupKey(String passphrase) =>
      _sync.openRemoteKeyfile(passphrase);

  /// Downloads the backup into the (just created) vault.
  Future<RestoreStats> restoreData({
    required String email,
    ProgressCallback? onProgress,
  }) async {
    final stats = await _sync.restore(onProgress: onProgress);
    await _save(CloudSettings(email: email, protectionReady: true));
    return stats;
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _autoTimer?.cancel();
    super.dispose();
  }
}
