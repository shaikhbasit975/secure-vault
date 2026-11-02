import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/security/crypto_service.dart';

void main() {
  final crypto = CryptoService(iterations: 1000);

  test('encrypt then decrypt returns the original text', () async {
    final key = crypto.randomBytes(32);
    final message = utf8.encode('Bank PIN 4821 \u2713');
    final encrypted = await crypto.encrypt(key, message);
    expect(encrypted, isNot(equals(message)));
    final decrypted = await crypto.decrypt(key, encrypted);
    expect(utf8.decode(decrypted), 'Bank PIN 4821 \u2713');
  });

  test('same plaintext encrypts differently every time (random nonce)', () async {
    final key = crypto.randomBytes(32);
    final a = await crypto.encrypt(key, utf8.encode('same'));
    final b = await crypto.encrypt(key, utf8.encode('same'));
    expect(a, isNot(equals(b)));
  });

  test('a modified ciphertext is rejected', () async {
    final key = crypto.randomBytes(32);
    final encrypted = await crypto.encrypt(key, utf8.encode('secret'));
    final tampered = Uint8List.fromList(encrypted);
    tampered[tampered.length ~/ 2] ^= 0x01;
    expect(() => crypto.decrypt(key, tampered), throwsA(isA<CryptoException>()));
  });

  test('the wrong key is rejected', () async {
    final encrypted = await crypto.encrypt(crypto.randomBytes(32), utf8.encode('x'));
    expect(
      () => crypto.decrypt(crypto.randomBytes(32), encrypted),
      throwsA(isA<CryptoException>()),
    );
  });

  test('different associated data is rejected', () async {
    final key = crypto.randomBytes(32);
    final encrypted = await crypto.encrypt(key, utf8.encode('x'), aad: utf8.encode('a'));
    expect(
      () => crypto.decrypt(key, encrypted, aad: utf8.encode('b')),
      throwsA(isA<CryptoException>()),
    );
  });

  test('too short data is rejected', () {
    expect(
      () => crypto.decrypt(crypto.randomBytes(32), Uint8List(5)),
      throwsA(isA<CryptoException>()),
    );
  });

  test('key derivation is deterministic and salt dependent', () async {
    final salt = crypto.randomBytes(16);
    final a = await crypto.deriveKey('123456', salt, 1000);
    final b = await crypto.deriveKey('123456', salt, 1000);
    final c = await crypto.deriveKey('123456', crypto.randomBytes(16), 1000);
    expect(a, equals(b));
    expect(a, isNot(equals(c)));
    expect(a.length, 32);
  });
}
