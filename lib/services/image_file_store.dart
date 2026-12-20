import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/security/crypto_service.dart';
import '../core/security/vault_session.dart';

enum ImageFileKind { image, thumb }

/// Stores every picture and its thumbnail as an AES-256-GCM encrypted file in
/// the app's private storage. Plain image bytes are never written to disk.
class ImageFileStore {
  ImageFileStore({
    required this.crypto,
    required this.session,
    required this.directory,
  });

  final CryptoService crypto;
  final VaultSession session;
  final Directory directory;

  static const maxImageBytes = 30 * 1024 * 1024;

  File _file(String id, ImageFileKind kind) =>
      File('${directory.path}/$id.${kind == ImageFileKind.image ? 'img' : 'thm'}');

  List<int> _aad(String id, ImageFileKind kind) =>
      utf8.encode('securevault:file:${kind.name}:$id');

  Future<void> _writeAtomic(File file, Uint8List bytes) async {
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
  }

  Future<void> save(String id, Uint8List image, Uint8List thumb) async {
    await directory.create(recursive: true);
    final key = session.key;
    await _writeAtomic(
      _file(id, ImageFileKind.image),
      await crypto.encrypt(key, image, aad: _aad(id, ImageFileKind.image)),
    );
    await _writeAtomic(
      _file(id, ImageFileKind.thumb),
      await crypto.encrypt(key, thumb, aad: _aad(id, ImageFileKind.thumb)),
    );
  }

  /// Decrypts a stored file. Throws [CryptoException] if it was tampered with.
  Future<Uint8List> read(String id, ImageFileKind kind) async {
    final bytes = await _file(id, kind).readAsBytes();
    return crypto.decrypt(session.key, bytes, aad: _aad(id, kind));
  }

  /// Ciphertext exactly as stored (used for cloud backup/restore).
  Future<Uint8List?> readRaw(String id, ImageFileKind kind) async {
    final file = _file(id, kind);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  Future<void> writeRaw(String id, ImageFileKind kind, Uint8List bytes) async {
    await directory.create(recursive: true);
    await _writeAtomic(_file(id, kind), bytes);
  }

  Future<bool> exists(String id) async =>
      await _file(id, ImageFileKind.image).exists() &&
      await _file(id, ImageFileKind.thumb).exists();

  Future<void> delete(String id) async {
    for (final kind in ImageFileKind.values) {
      final file = _file(id, kind);
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> deleteAll() async {
    if (!await directory.exists()) return;
    await for (final entity in directory.list()) {
      if (entity is File) await entity.delete();
    }
  }
}
