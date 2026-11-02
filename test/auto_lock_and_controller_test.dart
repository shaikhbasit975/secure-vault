import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/security/auth_service.dart';
import 'package:secure_vault/core/security/auto_lock_policy.dart';
import 'package:secure_vault/core/security/crypto_service.dart';
import 'package:secure_vault/core/security/vault_session.dart';
import 'package:secure_vault/providers/auth_controller.dart';
import 'package:secure_vault/providers/settings_controller.dart';

import 'helpers/fakes.dart';

void main() {
  group('AutoLockPolicy', () {
    const policy = AutoLockPolicy();
    final t0 = DateTime(2026, 11, 1, 12);

    test('0 seconds locks immediately', () {
      expect(
        policy.shouldLock(backgroundedAt: t0, now: t0, autoLockSeconds: 0),
        isTrue,
      );
    });

    test('does not lock before the delay and locks after it', () {
      expect(
        policy.shouldLock(
          backgroundedAt: t0,
          now: t0.add(const Duration(seconds: 29)),
          autoLockSeconds: 30,
        ),
        isFalse,
      );
      expect(
        policy.shouldLock(
          backgroundedAt: t0,
          now: t0.add(const Duration(seconds: 30)),
          autoLockSeconds: 30,
        ),
        isTrue,
      );
    });

    test('a clock moved backwards locks', () {
      expect(
        policy.shouldLock(
          backgroundedAt: t0,
          now: t0.subtract(const Duration(minutes: 5)),
          autoLockSeconds: 60,
        ),
        isTrue,
      );
    });
  });

  group('AuthController', () {
    late MemorySecureStore store;
    late VaultSession session;
    late AuthController controller;
    late FakeBiometricGate biometric;

    setUp(() {
      store = MemorySecureStore();
      session = VaultSession();
      biometric = FakeBiometricGate();
      controller = AuthController(
        auth: AuthService(store: store, crypto: CryptoService(iterations: 1000)),
        session: session,
        biometric: biometric,
        settings: SettingsController(store),
        splashMinimum: Duration.zero,
      );
    });

    tearDown(() => controller.dispose());

    test('first run requires creating a PIN', () async {
      await controller.init();
      expect(controller.status, AuthStatus.setupRequired);
    });

    test('create PIN unlocks, lock clears the key from memory', () async {
      await controller.init();
      expect(await controller.createPin('482913'), isTrue);
      expect(controller.status, AuthStatus.unlocked);
      expect(session.isUnlocked, isTrue);

      controller.lock();
      expect(controller.status, AuthStatus.locked);
      expect(session.isUnlocked, isFalse);
      expect(() => session.key, throwsA(isA<VaultLockedException>()));
    });

    test('wrong PIN keeps the vault locked with a clear message', () async {
      await controller.init();
      await controller.createPin('482913');
      controller.lock();

      expect(await controller.unlockWithPin('111222'), isFalse);
      expect(controller.status, AuthStatus.locked);
      expect(controller.errorMessage, contains('Incorrect PIN'));
      expect(session.isUnlocked, isFalse);

      expect(await controller.unlockWithPin('482913'), isTrue);
      expect(controller.status, AuthStatus.unlocked);
    });

    test('five wrong PINs trigger a visible lock-out', () async {
      await controller.init();
      await controller.createPin('482913');
      controller.lock();
      for (var i = 0; i < 5; i++) {
        await controller.unlockWithPin('111222');
      }
      expect(controller.lockoutRemaining, greaterThan(Duration.zero));
    });

    test('biometrics are offered only when available', () async {
      biometric.available = true;
      await controller.init();
      await controller.createPin('482913');
      expect(controller.status, AuthStatus.offerBiometric);
      await controller.finishBiometricOffer(enable: true);
      expect(controller.status, AuthStatus.unlocked);

      controller.lock();
      expect(await controller.unlockWithBiometric(), isTrue);
      expect(session.isUnlocked, isTrue);
    });

    test('wiping the vault returns to first-run setup', () async {
      await controller.init();
      await controller.createPin('482913');
      var deleted = false;
      await controller.wipeVault(() async => deleted = true);
      expect(deleted, isTrue);
      expect(controller.status, AuthStatus.setupRequired);
      expect(store.data, isEmpty);
    });
  });
}
