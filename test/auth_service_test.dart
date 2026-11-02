import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/security/auth_service.dart';
import 'package:secure_vault/core/security/crypto_service.dart';

import 'helpers/fakes.dart';

void main() {
  late MemorySecureStore store;
  late AuthService auth;
  late DateTime now;

  setUp(() {
    store = MemorySecureStore();
    now = DateTime(2026, 11, 1, 12);
    auth = AuthService(
      store: store,
      crypto: CryptoService(iterations: 1000),
      clock: () => now,
    );
  });

  test('a fresh install has no vault', () async {
    expect(await auth.isSetUp(), isFalse);
  });

  test('create vault then unlock with the correct PIN', () async {
    final created = await auth.createVault('482913');
    expect(await auth.isSetUp(), isTrue);
    final result = await auth.unlock('482913');
    expect(result.status, UnlockStatus.success);
    expect(result.key, equals(created));
  });

  test('the PIN is never stored in plain text', () async {
    await auth.createVault('482913');
    for (final value in store.data.values) {
      expect(value.contains('482913'), isFalse);
    }
  });

  test('a wrong PIN is rejected and reports remaining attempts', () async {
    await auth.createVault('482913');
    final result = await auth.unlock('000111');
    expect(result.status, UnlockStatus.wrongPin);
    expect(result.attemptsLeft, 4);
    expect(result.key, isNull);
  });

  test('repeated wrong PINs cause a lock-out that expires', () async {
    await auth.createVault('482913');
    for (var i = 0; i < 4; i++) {
      expect((await auth.unlock('111222')).status, UnlockStatus.wrongPin);
    }
    final fifth = await auth.unlock('111222');
    expect(fifth.status, UnlockStatus.lockedOut);
    expect(fifth.lockRemaining, const Duration(seconds: 30));

    // Even the correct PIN is refused while locked out.
    expect((await auth.unlock('482913')).status, UnlockStatus.lockedOut);

    now = now.add(const Duration(seconds: 31));
    expect((await auth.unlock('482913')).status, UnlockStatus.success);
    expect(await auth.lockoutRemaining(), Duration.zero);
  });

  test('lock-out grows with further failures', () async {
    await auth.createVault('482913');
    for (var i = 0; i < 5; i++) {
      await auth.unlock('111222');
    }
    now = now.add(const Duration(seconds: 31));
    final sixth = await auth.unlock('111222');
    expect(sixth.status, UnlockStatus.lockedOut);
    expect(sixth.lockRemaining, const Duration(seconds: 60));
  });

  test('changing the PIN keeps the same vault key', () async {
    final created = await auth.createVault('482913');
    final changed = await auth.changePin(oldPin: '482913', newPin: '907315');
    expect(changed.status, UnlockStatus.success);
    expect((await auth.unlock('482913')).status, UnlockStatus.wrongPin);
    final unlocked = await auth.unlock('907315');
    expect(unlocked.status, UnlockStatus.success);
    expect(unlocked.key, equals(created));
  });

  test('changing the PIN with a wrong current PIN fails', () async {
    await auth.createVault('482913');
    final result = await auth.changePin(oldPin: '000111', newPin: '907315');
    expect(result.status, UnlockStatus.wrongPin);
    expect((await auth.unlock('482913')).status, UnlockStatus.success);
  });

  test('invalid PIN formats are refused at creation', () async {
    expect(() => auth.createVault('12345'), throwsArgumentError);
    expect(() => auth.createVault('12a456'), throwsArgumentError);
  });

  test('biometric key can be stored, read and cleared', () async {
    final key = await auth.createVault('482913');
    await auth.storeBiometricKey(key);
    expect(await auth.readBiometricKey(), isNotNull);
    await auth.clearBiometricKey();
    expect(await auth.readBiometricKey(), isNull);
  });

  test('wipe removes every secret', () async {
    await auth.createVault('482913');
    await auth.wipe();
    expect(await auth.isSetUp(), isFalse);
    expect(store.data, isEmpty);
  });
}
