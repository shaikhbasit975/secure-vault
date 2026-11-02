import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class CryptoException implements Exception {
  const CryptoException(this.message);
  final String message;

  @override
  String toString() => 'CryptoException: $message';
}

/// Thin wrapper around the reviewed `cryptography` package.
///
/// * AES-256-GCM for authenticated encryption (random 96-bit nonce per call).
/// * PBKDF2-HMAC-SHA256 for password based key derivation, run in a
///   background isolate so the UI never freezes.
/// No custom cryptographic primitives are implemented here.
class CryptoService {
  CryptoService({this.iterations = defaultIterations, Random? random})
      : _random = random ?? Random.secure();

  static const defaultIterations = 300000;
  static const keyLength = 32;
  static const nonceLength = 12;
  static const macLength = 16;

  /// Iteration count used when deriving *new* keys. Stored records keep their
  /// own count, so this can be raised in future versions.
  final int iterations;
  final Random _random;
  final AesGcm _aes = AesGcm.with256bits();

  Uint8List randomBytes(int length) {
    return Uint8List.fromList(
      List<int>.generate(length, (_) => _random.nextInt(256)),
    );
  }

  Future<Uint8List> deriveKey(
    String secret,
    Uint8List salt,
    int iterationCount,
  ) {
    return _deriveInIsolate(secret, salt, iterationCount);
  }

  /// Returns nonce || ciphertext || tag.
  Future<Uint8List> encrypt(
    Uint8List key,
    List<int> plainText, {
    List<int> aad = const <int>[],
  }) async {
    try {
      final box = await _aes.encrypt(
        plainText,
        secretKey: SecretKey(key),
        aad: aad,
      );
      return Uint8List.fromList(box.concatenation());
    } catch (_) {
      throw const CryptoException('Encryption failed');
    }
  }

  /// Throws [CryptoException] if the key, the data or the AAD is wrong.
  Future<Uint8List> decrypt(
    Uint8List key,
    Uint8List data, {
    List<int> aad = const <int>[],
  }) async {
    if (data.length < nonceLength + macLength) {
      throw const CryptoException('Data is too short');
    }
    try {
      final box = SecretBox.fromConcatenation(
        data,
        nonceLength: nonceLength,
        macLength: macLength,
      );
      final clear = await _aes.decrypt(
        box,
        secretKey: SecretKey(key),
        aad: aad,
      );
      return Uint8List.fromList(clear);
    } catch (_) {
      throw const CryptoException('Authentication failed');
    }
  }

  static void wipe(Uint8List bytes) {
    bytes.fillRange(0, bytes.length, 0);
  }
}

Future<Uint8List> _deriveInIsolate(
  String secret,
  Uint8List salt,
  int iterations,
) {
  return Isolate.run(() => _derive(secret, salt, iterations));
}

Future<Uint8List> _derive(String secret, Uint8List salt, int iterations) async {
  final kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  final key = await kdf.deriveKeyFromPassword(password: secret, nonce: salt);
  return Uint8List.fromList(await key.extractBytes());
}
