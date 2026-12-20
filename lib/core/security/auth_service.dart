import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../utils/validators.dart';
import 'crypto_service.dart';
import 'secure_store.dart';

enum UnlockStatus { success, wrongPin, lockedOut }

class UnlockResult {
  const UnlockResult._(
    this.status, {
    this.key,
    this.attemptsLeft = 0,
    this.lockRemaining = Duration.zero,
  });

  factory UnlockResult.success(Uint8List key) =>
      UnlockResult._(UnlockStatus.success, key: key);

  factory UnlockResult.wrong(int attemptsLeft) =>
      UnlockResult._(UnlockStatus.wrongPin, attemptsLeft: attemptsLeft);

  factory UnlockResult.lockedOut(Duration remaining) =>
      UnlockResult._(UnlockStatus.lockedOut, lockRemaining: remaining);

  final UnlockStatus status;
  final Uint8List? key;
  final int attemptsLeft;
  final Duration lockRemaining;
}

class _VaultRecord {
  const _VaultRecord({
    required this.salt,
    required this.iterations,
    required this.wrappedKey,
  });

  final Uint8List salt;
  final int iterations;
  final Uint8List wrappedKey;

  Map<String, dynamic> toJson() => {
        'v': 1,
        'salt': base64Encode(salt),
        'iter': iterations,
        'wrapped': base64Encode(wrappedKey),
      };

  factory _VaultRecord.fromJson(Map<String, dynamic> json) => _VaultRecord(
        salt: base64Decode(json['salt'] as String),
        iterations: json['iter'] as int,
        wrappedKey: base64Decode(json['wrapped'] as String),
      );
}

/// PIN handling and key management.
///
/// Architecture:
///  * A random 256-bit vault key (DEK) encrypts all notes and credentials.
///  * The DEK is wrapped (AES-256-GCM) with a key derived from the PIN using
///    PBKDF2-HMAC-SHA256 and a random salt. The PIN itself is never stored;
///    the authenticated unwrap is the PIN verifier.
///  * The wrapped DEK lives in Keystore-backed secure storage.
///  * Wrong attempts are counted and cause growing lock-outs.
class AuthService {
  AuthService({
    required SecureStore store,
    required CryptoService crypto,
    DateTime Function()? clock,
  })  : _store = store,
        _crypto = crypto,
        _clock = clock ?? DateTime.now;

  static const maxFreeAttempts = 5;
  static const _recordKey = 'vault.record';
  static const _biometricKey = 'vault.bio';
  static const _attemptsKey = 'vault.attempts';
  static const _lockUntilKey = 'vault.lock_until';
  static const _recoveryKey = 'vault.recovery';
  static const _maxLockout = Duration(hours: 1);

  final SecureStore _store;
  final CryptoService _crypto;
  final DateTime Function() _clock;

  List<int> get _wrapAad => utf8.encode('securevault:dek:v1');
  List<int> get _recoveryAad => utf8.encode('securevault:recovery:v1');

  Future<bool> isSetUp() async => (await _store.read(_recordKey)) != null;

  /// Creates a brand-new vault key protected by [pin] and returns it.
  Future<Uint8List> createVault(String pin) async {
    final dek = _crypto.randomBytes(CryptoService.keyLength);
    await installVault(pin, dek);
    return dek;
  }

  /// Protects an existing vault key [dek] with [pin] and clears the failed
  /// attempt counter. Used when the key was recovered (Google reset) or
  /// restored from a backup on a new phone.
  Future<void> installVault(String pin, Uint8List dek) async {
    if (!Validators.isValidPin(pin)) {
      throw ArgumentError('PIN must be exactly 6 digits');
    }
    await _writeRecord(pin, dek);
    await _resetAttempts();
  }

  // ---- PIN recovery through the connected Google account -------------------
  //
  // A random 256-bit recovery key R is generated. The phone keeps the vault
  // key wrapped with R (Keystore-backed storage); R itself is stored ONLY in
  // the user's Google account. Neither half is useful alone: a thief with the
  // phone cannot unwrap the vault key, and someone with only the Google
  // account has no vault data.

  Future<bool> hasRecovery() async => (await _store.read(_recoveryKey)) != null;

  /// Creates a recovery key, stores the wrapped vault key locally and returns
  /// the recovery key so the caller can place it in the Google account.
  Future<Uint8List> createRecovery(Uint8List dek) async {
    final recoveryKey = _crypto.randomBytes(CryptoService.keyLength);
    final wrapped = await _crypto.encrypt(recoveryKey, dek, aad: _recoveryAad);
    await _store.write(_recoveryKey, base64Encode(wrapped));
    return recoveryKey;
  }

  /// Returns the vault key, or null if [recoveryKey] is wrong or missing.
  Future<Uint8List?> recoverDek(Uint8List recoveryKey) async {
    final raw = await _store.read(_recoveryKey);
    if (raw == null) return null;
    try {
      return await _crypto.decrypt(recoveryKey, base64Decode(raw), aad: _recoveryAad);
    } on CryptoException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> clearRecovery() => _store.delete(_recoveryKey);

  Future<UnlockResult> unlock(String pin) async {
    final remaining = await lockoutRemaining();
    if (remaining > Duration.zero) return UnlockResult.lockedOut(remaining);
    if (!Validators.isValidPin(pin)) return _registerFailure();

    final raw = await _store.read(_recordKey);
    if (raw == null) throw StateError('Vault has not been created');
    final record = _VaultRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);

    final kek = await _crypto.deriveKey(pin, record.salt, record.iterations);
    try {
      final dek = await _crypto.decrypt(kek, record.wrappedKey, aad: _wrapAad);
      await _resetAttempts();
      return UnlockResult.success(dek);
    } on CryptoException {
      return await _registerFailure();
    } finally {
      CryptoService.wipe(kek);
    }
  }

  /// Verifies [oldPin] (counting failures like a normal unlock) and re-wraps
  /// the same vault key with [newPin]. Stored data is not re-encrypted.
  Future<UnlockResult> changePin({
    required String oldPin,
    required String newPin,
  }) async {
    if (!Validators.isValidPin(newPin)) {
      throw ArgumentError('PIN must be exactly 6 digits');
    }
    final result = await unlock(oldPin);
    if (result.status != UnlockStatus.success) return result;
    final dek = result.key!;
    try {
      await _writeRecord(newPin, dek);
    } finally {
      CryptoService.wipe(dek);
    }
    return UnlockResult.success(Uint8List(0));
  }

  Future<Duration> lockoutRemaining() async {
    final raw = await _store.read(_lockUntilKey);
    final until = int.tryParse(raw ?? '');
    if (until == null) return Duration.zero;
    var remaining = DateTime.fromMillisecondsSinceEpoch(until).difference(_clock());
    if (remaining <= Duration.zero) return Duration.zero;
    if (remaining > _maxLockout) remaining = _maxLockout;
    return remaining;
  }

  Future<void> storeBiometricKey(Uint8List dek) =>
      _store.write(_biometricKey, base64Encode(dek));

  Future<Uint8List?> readBiometricKey() async {
    final raw = await _store.read(_biometricKey);
    if (raw == null) return null;
    try {
      return base64Decode(raw);
    } on FormatException {
      return null;
    }
  }

  Future<void> clearBiometricKey() => _store.delete(_biometricKey);

  /// Removes every secret and counter (vault key record, biometric key, ...).
  Future<void> wipe() => _store.deleteAll();

  Future<void> _writeRecord(String pin, Uint8List dek) async {
    final salt = _crypto.randomBytes(16);
    final iterations = _crypto.iterations;
    final kek = await _crypto.deriveKey(pin, salt, iterations);
    try {
      final wrapped = await _crypto.encrypt(kek, dek, aad: _wrapAad);
      final record = _VaultRecord(salt: salt, iterations: iterations, wrappedKey: wrapped);
      await _store.write(_recordKey, jsonEncode(record.toJson()));
    } finally {
      CryptoService.wipe(kek);
    }
  }

  Future<UnlockResult> _registerFailure() async {
    final previous = int.tryParse(await _store.read(_attemptsKey) ?? '') ?? 0;
    final attempts = previous + 1;
    await _store.write(_attemptsKey, '$attempts');
    if (attempts >= maxFreeAttempts) {
      final steps = min(attempts - maxFreeAttempts, 7);
      final seconds = min(30 * (1 << steps), _maxLockout.inSeconds);
      final until = _clock().add(Duration(seconds: seconds));
      await _store.write(_lockUntilKey, '${until.millisecondsSinceEpoch}');
      return UnlockResult.lockedOut(Duration(seconds: seconds));
    }
    return UnlockResult.wrong(maxFreeAttempts - attempts);
  }

  Future<void> _resetAttempts() async {
    await _store.delete(_attemptsKey);
    await _store.delete(_lockUntilKey);
  }
}
