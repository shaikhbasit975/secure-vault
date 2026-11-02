import 'package:local_auth/local_auth.dart';

import 'auto_lock_guard.dart';

abstract class BiometricGate {
  Future<bool> isAvailable();
  Future<bool> authenticate(String reason);
}

/// Uses the Android biometric API through `local_auth`.
class LocalAuthBiometricGate implements BiometricGate {
  LocalAuthBiometricGate(this._guard, {LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final AutoLockGuard _guard;
  final LocalAuthentication _auth;

  @override
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) {
    return _guard.runSuspended(() async {
      try {
        return await _auth.authenticate(
          localizedReason: reason,
          options: const AuthenticationOptions(
            biometricOnly: true,
            stickyAuth: true,
          ),
        );
      } catch (_) {
        return false;
      }
    });
  }
}
