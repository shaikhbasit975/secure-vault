import 'dart:convert';
import 'dart:typed_data';

import '../core/security/crypto_service.dart';
import '../models/credential.dart';
import '../models/note.dart';

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

class BackupPayload {
  const BackupPayload({required this.notes, required this.credentials});
  final List<Note> notes;
  final List<Credential> credentials;
}

/// Encrypted backup file format (JSON text):
/// {format, v, kdf, iter, salt, data}
/// `data` = AES-256-GCM(nonce|ciphertext|tag) of the JSON payload, keyed from
/// a user-chosen backup password via PBKDF2-HMAC-SHA256. The GCM tag verifies
/// integrity: a wrong password or any modified byte is rejected before
/// anything is imported.
class BackupService {
  BackupService(this._crypto, {int? iterations})
      : _iterations = iterations ?? CryptoService.defaultIterations;

  static const format = 'securevault-backup';
  static const version = 1;
  static const _maxFileChars = 40 * 1024 * 1024;
  static const _maxIterations = 3000000;

  final CryptoService _crypto;
  final int _iterations;

  List<int> _aad(int iterations) =>
      utf8.encode('$format|v$version|$iterations');

  Future<String> export({
    required String password,
    required List<Note> notes,
    required List<Credential> credentials,
  }) async {
    final salt = _crypto.randomBytes(16);
    final key = await _crypto.deriveKey(password, salt, _iterations);
    try {
      final body = utf8.encode(jsonEncode({
        'exportedAt': DateTime.now().millisecondsSinceEpoch,
        'notes': notes.map((n) => n.toJson()).toList(),
        'credentials': credentials.map((c) => c.toJson()).toList(),
      }));
      final encrypted = await _crypto.encrypt(key, body, aad: _aad(_iterations));
      return jsonEncode({
        'format': format,
        'v': version,
        'kdf': 'pbkdf2-hmac-sha256',
        'iter': _iterations,
        'salt': base64Encode(salt),
        'data': base64Encode(encrypted),
      });
    } finally {
      CryptoService.wipe(key);
    }
  }

  Future<BackupPayload> import({
    required String password,
    required String fileContent,
  }) async {
    if (fileContent.length > _maxFileChars) {
      throw const BackupException('This file is too large to be a backup.');
    }
    final Map<String, dynamic> container;
    final Uint8List salt;
    final Uint8List data;
    final int iterations;
    try {
      container = jsonDecode(fileContent) as Map<String, dynamic>;
      if (container['format'] != format || container['v'] != version) {
        throw const FormatException();
      }
      iterations = container['iter'] as int;
      salt = base64Decode(container['salt'] as String);
      data = base64Decode(container['data'] as String);
      if (iterations < 1 || iterations > _maxIterations || salt.length != 16) {
        throw const FormatException();
      }
    } catch (_) {
      throw const BackupException('This is not a valid Secure Vault backup.');
    }

    final key = await _crypto.deriveKey(password, salt, iterations);
    final Uint8List clear;
    try {
      clear = await _crypto.decrypt(key, data, aad: _aad(iterations));
    } on CryptoException {
      throw const BackupException(
        'Wrong password, or the backup file is damaged.',
      );
    } finally {
      CryptoService.wipe(key);
    }

    try {
      final json = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      final notes = (json['notes'] as List<dynamic>)
          .map((e) => Note.fromJson(e as Map<String, dynamic>))
          .toList();
      final credentials = (json['credentials'] as List<dynamic>)
          .map((e) => Credential.fromJson(e as Map<String, dynamic>))
          .toList();
      return BackupPayload(notes: notes, credentials: credentials);
    } catch (_) {
      throw const BackupException('The backup content is invalid.');
    }
  }
}
