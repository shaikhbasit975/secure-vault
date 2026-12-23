import 'dart:convert';
import 'dart:typed_data';

import '../core/database/app_database.dart';
import '../core/database/encrypted_repository.dart';
import '../core/security/crypto_service.dart';
import 'cloud_storage.dart';
import 'image_file_store.dart';

class BackupStats {
  const BackupStats({required this.uploadedFiles, required this.images});
  final int uploadedFiles;
  final int images;
}

class RestoreStats {
  const RestoreStats({
    required this.notes,
    required this.credentials,
    required this.folders,
    required this.images,
    required this.skippedImages,
  });
  final int notes;
  final int credentials;
  final int folders;
  final int images;
  final int skippedImages;
}

typedef ProgressCallback = void Function(int done, int total);

/// Encrypted backup of the vault in the user's Google Drive app folder.
///
/// Files in the cloud:
///  * `data.json`     - the encrypted database rows (ciphertext only).
///  * `img_<id>.bin`, `thm_<id>.bin` - encrypted pictures (ciphertext only).
///  * `keyfile.json`  - the vault key wrapped with the user's *backup
///                      passphrase* (PBKDF2 + AES-256-GCM). Without the
///                      passphrase the backup cannot be opened.
///  * `recovery.json` - a random recovery key used only for PIN reset on the
///                      original phone (see AuthService.createRecovery).
///
/// Nothing readable is ever uploaded: rows and pictures are copied exactly as
/// they are stored on the phone.
class CloudSyncService {
  CloudSyncService({
    required this.storage,
    required this.crypto,
    required this.repositories,
    required this.files,
    int? iterations,
  }) : _iterations = iterations ?? CryptoService.defaultIterations;

  static const recoveryFile = 'recovery.json';
  static const keyFile = 'keyfile.json';
  static const dataFile = 'data.json';
  static const _maxIterations = 3000000;

  final CloudStorage storage;
  final CryptoService crypto;

  /// Keyed by table name (see [AppDatabase.allTables]).
  final Map<String, EncryptedRepository<dynamic>> repositories;
  final ImageFileStore files;
  final int _iterations;

  List<int> _keyAad(int iterations) =>
      utf8.encode('securevault:keyfile:v1|$iterations');

  EncryptedRepository<dynamic> _repo(String table) => repositories[table]!;

  // ---- key file (backup passphrase) ---------------------------------------

  Future<void> uploadKeyfile(Uint8List dek, String passphrase) async {
    final salt = crypto.randomBytes(16);
    final kek = await crypto.deriveKey(passphrase, salt, _iterations);
    try {
      final wrapped = await crypto.encrypt(kek, dek, aad: _keyAad(_iterations));
      await storage.put(
        keyFile,
        Uint8List.fromList(utf8.encode(jsonEncode({
          'v': 1,
          'kdf': 'pbkdf2-hmac-sha256',
          'iter': _iterations,
          'salt': base64Encode(salt),
          'wrapped': base64Encode(wrapped),
        }))),
      );
    } finally {
      CryptoService.wipe(kek);
    }
  }

  /// Number of files in the cloud folder (also proves that access works).
  Future<int> ping() async => (await storage.list()).length;

  Future<bool> hasBackup() async {
    final list = await storage.list();
    return list.containsKey(keyFile) && list.containsKey(dataFile);
  }

  /// Opens the vault key from the cloud key file with the backup passphrase.
  Future<Uint8List> openRemoteKeyfile(String passphrase) async {
    final raw = await storage.get(keyFile);
    if (raw == null) {
      throw const CloudException('No backup was found in this Google account.');
    }
    final int iterations;
    final Uint8List salt;
    final Uint8List wrapped;
    try {
      final json = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      iterations = json['iter'] as int;
      salt = base64Decode(json['salt'] as String);
      wrapped = base64Decode(json['wrapped'] as String);
      if (iterations < 1 || iterations > _maxIterations) throw const FormatException();
    } catch (_) {
      throw const CloudException('The backup key file is damaged.');
    }
    final kek = await crypto.deriveKey(passphrase, salt, iterations);
    try {
      return await crypto.decrypt(kek, wrapped, aad: _keyAad(iterations));
    } on CryptoException {
      throw const CloudException('Wrong backup passphrase.');
    } finally {
      CryptoService.wipe(kek);
    }
  }

  // ---- PIN recovery key ----------------------------------------------------

  Future<void> uploadRecoveryKey(String email, Uint8List recoveryKey) {
    return storage.put(
      recoveryFile,
      Uint8List.fromList(utf8.encode(jsonEncode({
        'v': 1,
        'email': email.toLowerCase(),
        'key': base64Encode(recoveryKey),
      }))),
    );
  }

  Future<Uint8List> fetchRecoveryKey(String expectedEmail) async {
    final raw = await storage.get(recoveryFile);
    if (raw == null) {
      throw const CloudException(
        'PIN recovery is not set up in this Google account.',
      );
    }
    try {
      final json = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      if ((json['email'] as String).toLowerCase() != expectedEmail.toLowerCase()) {
        throw const CloudException('This recovery key belongs to another account.');
      }
      return base64Decode(json['key'] as String);
    } on CloudException {
      rethrow;
    } catch (_) {
      throw const CloudException('The recovery data is damaged.');
    }
  }

  Future<void> deleteRecoveryKey() => storage.remove(recoveryFile);

  // ---- backup ----------------------------------------------------------------

  String _imgName(String id) => 'img_$id.bin';
  String _thmName(String id) => 'thm_$id.bin';

  Future<BackupStats> backup({ProgressCallback? onProgress}) async {
    final remote = await storage.list();
    final imageRows = await _repo(AppDatabase.imagesTable).rawRows();
    final ids = imageRows.map((r) => r.id).toSet();

    final pending = <(String, String, ImageFileKind)>[];
    for (final id in ids) {
      if (!remote.containsKey(_imgName(id))) {
        pending.add((id, _imgName(id), ImageFileKind.image));
      }
      if (!remote.containsKey(_thmName(id))) {
        pending.add((id, _thmName(id), ImageFileKind.thumb));
      }
    }

    final total = pending.length + 1;
    var done = 0;
    var uploaded = 0;
    for (final (id, name, kind) in pending) {
      final bytes = await files.readRaw(id, kind);
      if (bytes != null) {
        await storage.put(name, bytes);
        uploaded++;
      }
      onProgress?.call(++done, total);
    }

    final tables = <String, dynamic>{};
    for (final table in AppDatabase.allTables) {
      final rows = await _repo(table).rawRows();
      tables[table] = [
        for (final row in rows)
          {'id': row.id, 'u': row.updatedAt, 'p': base64Encode(row.payload)},
      ];
    }
    await storage.put(
      dataFile,
      Uint8List.fromList(utf8.encode(jsonEncode({
        'v': 1,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'tables': tables,
      }))),
    );
    uploaded++;
    onProgress?.call(total, total);

    // Remove pictures that were deleted on the phone.
    for (final name in remote.keys) {
      final isImg = name.startsWith('img_') && name.endsWith('.bin');
      final isThm = name.startsWith('thm_') && name.endsWith('.bin');
      if (!isImg && !isThm) continue;
      final id = name.substring(4, name.length - 4);
      if (!ids.contains(id)) await storage.remove(name);
    }
    return BackupStats(uploadedFiles: uploaded, images: ids.length);
  }

  // ---- restore ---------------------------------------------------------------

  /// Downloads the backup into this (empty) vault. The caller must already
  /// have installed the vault key. Pictures are fetched first, so no row ever
  /// points to a missing file.
  Future<RestoreStats> restore({ProgressCallback? onProgress}) async {
    final raw = await storage.get(dataFile);
    if (raw == null) {
      throw const CloudException('No backup data was found in this Google account.');
    }
    final Map<String, List<RawRow>> tables = {};
    try {
      final json = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      final all = json['tables'] as Map<String, dynamic>;
      for (final table in AppDatabase.allTables) {
        final list = (all[table] as List<dynamic>? ?? const []);
        tables[table] = [
          for (final item in list)
            RawRow(
              id: (item as Map<String, dynamic>)['id'] as String,
              updatedAt: item['u'] as int,
              payload: base64Decode(item['p'] as String),
            ),
        ];
      }
    } catch (_) {
      throw const CloudException('The backup data is damaged.');
    }

    final imageRows = tables[AppDatabase.imagesTable]!;
    final total = imageRows.length * 2;
    var done = 0;
    final restorable = <RawRow>[];
    var skipped = 0;
    for (final row in imageRows) {
      final image = await storage.get(_imgName(row.id));
      onProgress?.call(++done, total);
      final thumb = await storage.get(_thmName(row.id));
      onProgress?.call(++done, total);
      if (image == null || thumb == null) {
        skipped++;
        continue;
      }
      await files.writeRaw(row.id, ImageFileKind.image, image);
      await files.writeRaw(row.id, ImageFileKind.thumb, thumb);
      restorable.add(row);
    }
    tables[AppDatabase.imagesTable] = restorable;

    for (final table in AppDatabase.allTables) {
      await _repo(table).replaceRaw(tables[table]!);
    }
    return RestoreStats(
      notes: tables[AppDatabase.notesTable]!.length,
      credentials: tables[AppDatabase.credentialsTable]!.length,
      folders: tables[AppDatabase.foldersTable]!.length,
      images: restorable.length,
      skippedImages: skipped,
    );
  }

  /// Deletes everything this app stored in the Google account.
  Future<void> deleteAllRemote() async {
    final remote = await storage.list();
    for (final name in remote.keys.toList()) {
      await storage.remove(name);
    }
  }
}
