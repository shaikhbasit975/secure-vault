import 'dart:io';
import 'dart:typed_data';

import 'package:secure_vault/core/database/app_database.dart';
import 'package:secure_vault/core/database/encrypted_repository.dart';
import 'package:secure_vault/core/security/crypto_service.dart';
import 'package:secure_vault/core/security/vault_session.dart';
import 'package:secure_vault/models/credential.dart';
import 'package:secure_vault/models/note.dart';
import 'package:secure_vault/models/vault_folder.dart';
import 'package:secure_vault/models/vault_image.dart';
import 'package:secure_vault/repositories/vault_repositories.dart';
import 'package:secure_vault/services/cloud_storage.dart';
import 'package:secure_vault/services/cloud_sync_service.dart';
import 'package:secure_vault/services/image_file_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final testCrypto = CryptoService(iterations: 1000);

/// A complete vault (database + encrypted files + key) in a temp folder,
/// standing in for one phone.
class TestDevice {
  TestDevice._(this.dir, this.database, this.session, this.files, this.notes,
      this.credentials, this.folders, this.images);

  final Directory dir;
  final AppDatabase database;
  final VaultSession session;
  final ImageFileStore files;
  final EncryptedRepository<Note> notes;
  final EncryptedRepository<Credential> credentials;
  final EncryptedRepository<VaultFolder> folders;
  final EncryptedRepository<VaultImage> images;

  Uint8List get key => session.key;

  static Future<TestDevice> create({Uint8List? key}) async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('vault_device_');
    final database = await AppDatabase.open(
      path: '${dir.path}/vault.db',
      factory: databaseFactoryFfi,
    );
    final session = VaultSession()..attach(key ?? testCrypto.randomBytes(32));
    return TestDevice._(
      dir,
      database,
      session,
      ImageFileStore(
        crypto: testCrypto,
        session: session,
        directory: Directory('${dir.path}/files'),
      ),
      createNotesRepository(db: database.db, crypto: testCrypto, session: session),
      createCredentialsRepository(db: database.db, crypto: testCrypto, session: session),
      createFoldersRepository(db: database.db, crypto: testCrypto, session: session),
      createImagesRepository(db: database.db, crypto: testCrypto, session: session),
    );
  }

  CloudSyncService sync(CloudStorage storage) => CloudSyncService(
        storage: storage,
        crypto: testCrypto,
        files: files,
        iterations: 1000,
        repositories: <String, EncryptedRepository<dynamic>>{
          AppDatabase.notesTable: notes,
          AppDatabase.credentialsTable: credentials,
          AppDatabase.foldersTable: folders,
          AppDatabase.imagesTable: images,
        },
      );

  Future<void> dispose() async {
    await database.close();
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  }
}

class InMemoryCloudStorage implements CloudStorage {
  final Map<String, Uint8List> data = {};

  @override
  Future<Map<String, CloudFile>> list() async => {
        for (final e in data.entries)
          e.key: CloudFile(id: e.key, name: e.key, size: e.value.length),
      };

  @override
  Future<void> put(String name, Uint8List bytes) async => data[name] = bytes;

  @override
  Future<Uint8List?> get(String name) async => data[name];

  @override
  Future<void> remove(String name) async => data.remove(name);
}
