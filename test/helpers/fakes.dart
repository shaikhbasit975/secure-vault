import 'package:secure_vault/core/security/biometric_gate.dart';
import 'package:secure_vault/core/security/secure_store.dart';
import 'package:secure_vault/services/google_account_service.dart';

class MemorySecureStore implements SecureStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<void> deleteAll() async => data.clear();
}

class FakeBiometricGate implements BiometricGate {
  FakeBiometricGate({this.available = false, this.succeeds = true});

  bool available;
  bool succeeds;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async => succeeds;
}

class FakeGoogleAccount implements GoogleAccount {
  FakeGoogleAccount(this.email);

  /// The account that "signs in" next (null = user cancelled).
  String? email;

  @override
  Future<String?> signIn({bool forceChooser = true}) async => email;

  @override
  Future<String?> signInSilently() async => email;

  @override
  Future<Map<String, String>> authHeaders() async => {};

  @override
  Future<void> signOut() async {}

  @override
  Future<void> disconnect() async {}
}
