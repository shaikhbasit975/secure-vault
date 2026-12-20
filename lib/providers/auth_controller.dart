import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/security/auth_service.dart';
import '../core/security/biometric_gate.dart';
import '../core/security/vault_session.dart';
import 'settings_controller.dart';

enum AuthStatus { loading, setupRequired, offerBiometric, locked, unlocked }

class AuthController extends ChangeNotifier {
  AuthController({
    required AuthService auth,
    required VaultSession session,
    required BiometricGate biometric,
    required SettingsController settings,
    Duration splashMinimum = const Duration(milliseconds: 900),
  })  : _auth = auth,
        _session = session,
        _biometric = biometric,
        _settings = settings,
        _splashMinimum = splashMinimum;

  final AuthService _auth;
  final VaultSession _session;
  final BiometricGate _biometric;
  final SettingsController _settings;
  final Duration _splashMinimum;

  AuthStatus _status = AuthStatus.loading;
  String? _error;
  bool _busy = false;
  bool _biometricAvailable = false;
  Duration _lockout = Duration.zero;
  Timer? _lockTimer;
  bool _disposed = false;

  AuthStatus get status => _status;
  String? get errorMessage => _error;
  bool get busy => _busy;
  bool get biometricAvailable => _biometricAvailable;
  Duration get lockoutRemaining => _lockout;
  bool get isUnlocked => _status == AuthStatus.unlocked;

  Future<void> init() async {
    final minimumSplash = Future<void>.delayed(_splashMinimum);
    var setUp = true;
    try {
      setUp = await _auth.isSetUp();
      _biometricAvailable = await _biometric.isAvailable();
      if (setUp) _lockout = await _auth.lockoutRemaining();
    } catch (_) {
      _error = 'Secure storage could not be read.';
    }
    await minimumSplash;
    _status = setUp ? AuthStatus.locked : AuthStatus.setupRequired;
    _setLockout(_lockout);
  }

  Future<bool> createPin(String pin) async {
    if (_busy) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final key = await _auth.createVault(pin);
      _session.attach(key);
      _biometricAvailable = await _biometric.isAvailable();
      _status = _biometricAvailable ? AuthStatus.offerBiometric : AuthStatus.unlocked;
      return true;
    } catch (_) {
      _error = 'Could not create the vault. Please try again.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> finishBiometricOffer({required bool enable}) async {
    if (enable && !await enableBiometric()) return;
    _status = AuthStatus.unlocked;
    notifyListeners();
  }

  Future<bool> unlockWithPin(String pin) async {
    if (_busy) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _auth.unlock(pin);
      switch (result.status) {
        case UnlockStatus.success:
          _session.attach(result.key!);
          _status = AuthStatus.unlocked;
          _setLockout(Duration.zero);
          return true;
        case UnlockStatus.wrongPin:
          final left = result.attemptsLeft;
          _error = 'Incorrect PIN. $left attempt${left == 1 ? '' : 's'} left '
              'before a temporary lock.';
          return false;
        case UnlockStatus.lockedOut:
          _setLockout(result.lockRemaining);
          return false;
      }
    } catch (_) {
      _error = 'Could not verify the PIN. Please try again.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Biometric success releases the Keystore-protected vault key. The PIN
  /// based key architecture is unchanged; biometrics never bypass encryption.
  Future<bool> unlockWithBiometric() async {
    if (!_settings.biometricEnabled || !_biometricAvailable) return false;
    if (_status != AuthStatus.locked) return false;
    final ok = await _biometric.authenticate('Unlock Secure Vault');
    if (!ok) return false;
    final key = await _auth.readBiometricKey();
    if (key == null) {
      await disableBiometric();
      _error = 'Biometric unlock was reset. Enter your PIN.';
      notifyListeners();
      return false;
    }
    _session.attach(key);
    _error = null;
    _status = AuthStatus.unlocked;
    notifyListeners();
    return true;
  }

  /// Finishes a Google PIN reset or a restore on a new phone: protects the
  /// recovered vault key with [newPin] and unlocks.
  Future<bool> installRecoveredVault({
    required Uint8List dek,
    required String newPin,
  }) async {
    try {
      await _auth.installVault(newPin, dek);
      _session.attach(dek);
      _biometricAvailable = await _biometric.isAvailable();
      _error = null;
      _status = AuthStatus.unlocked;
      _setLockout(Duration.zero);
      notifyListeners();
      return true;
    } catch (_) {
      _error = 'Could not set the new PIN. Please try again.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> enableBiometric() async {
    if (!_session.isUnlocked) return false;
    _biometricAvailable = await _biometric.isAvailable();
    if (!_biometricAvailable) return false;
    final ok = await _biometric.authenticate('Confirm to enable biometric unlock');
    if (!ok) return false;
    await _auth.storeBiometricKey(_session.key);
    await _settings.setBiometricEnabled(true);
    notifyListeners();
    return true;
  }

  Future<void> disableBiometric() async {
    await _auth.clearBiometricKey();
    await _settings.setBiometricEnabled(false);
    notifyListeners();
  }

  Future<UnlockResult> changePin({
    required String oldPin,
    required String newPin,
  }) async {
    final result = await _auth.changePin(oldPin: oldPin, newPin: newPin);
    if (result.status == UnlockStatus.lockedOut) {
      _setLockout(result.lockRemaining);
    }
    return result;
  }

  /// Zero-fills the in-memory key and shows the unlock screen.
  void lock() {
    if (_status != AuthStatus.unlocked && _status != AuthStatus.offerBiometric) {
      return;
    }
    _session.lock();
    _error = null;
    _status = AuthStatus.locked;
    notifyListeners();
    unawaited(_refreshLockout());
  }

  /// Deletes all records via [deleteData], then every secret and setting, and
  /// returns to first-run setup.
  Future<void> wipeVault(Future<void> Function() deleteData) async {
    await deleteData();
    await _auth.wipe();
    await _settings.reset();
    _session.lock();
    _error = null;
    _setLockout(Duration.zero);
    _status = AuthStatus.setupRequired;
    notifyListeners();
  }

  Future<void> _refreshLockout() async {
    try {
      _setLockout(await _auth.lockoutRemaining());
    } catch (_) {
      _setLockout(Duration.zero);
    }
  }

  void _setLockout(Duration remaining) {
    _lockTimer?.cancel();
    _lockTimer = null;
    _lockout = remaining;
    if (remaining > Duration.zero) {
      _lockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        _lockout -= const Duration(seconds: 1);
        if (_lockout <= Duration.zero) {
          _lockout = Duration.zero;
          timer.cancel();
          _error = null;
        }
        notifyListeners();
      });
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _lockTimer?.cancel();
    super.dispose();
  }
}
