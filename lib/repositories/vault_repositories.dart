import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';
import '../core/database/encrypted_repository.dart';
import '../core/security/crypto_service.dart';
import '../core/security/vault_session.dart';
import '../models/credential.dart';
import '../models/note.dart';
import '../models/vault_folder.dart';
import '../models/vault_image.dart';

EncryptedRepository<Note> createNotesRepository({
  required Database db,
  required CryptoService crypto,
  required VaultSession session,
}) {
  return EncryptedRepository<Note>(
    db: db,
    crypto: crypto,
    session: session,
    table: AppDatabase.notesTable,
    aadTag: 'note',
    toJson: (n) => n.toJson(),
    fromJson: Note.fromJson,
    idOf: (n) => n.id,
    updatedAtOf: (n) => n.updatedAt,
  );
}

EncryptedRepository<Credential> createCredentialsRepository({
  required Database db,
  required CryptoService crypto,
  required VaultSession session,
}) {
  return EncryptedRepository<Credential>(
    db: db,
    crypto: crypto,
    session: session,
    table: AppDatabase.credentialsTable,
    aadTag: 'credential',
    toJson: (c) => c.toJson(),
    fromJson: Credential.fromJson,
    idOf: (c) => c.id,
    updatedAtOf: (c) => c.updatedAt,
  );
}

EncryptedRepository<VaultFolder> createFoldersRepository({
  required Database db,
  required CryptoService crypto,
  required VaultSession session,
}) {
  return EncryptedRepository<VaultFolder>(
    db: db,
    crypto: crypto,
    session: session,
    table: AppDatabase.foldersTable,
    aadTag: 'folder',
    toJson: (f) => f.toJson(),
    fromJson: VaultFolder.fromJson,
    idOf: (f) => f.id,
    updatedAtOf: (f) => f.updatedAt,
  );
}

EncryptedRepository<VaultImage> createImagesRepository({
  required Database db,
  required CryptoService crypto,
  required VaultSession session,
}) {
  return EncryptedRepository<VaultImage>(
    db: db,
    crypto: crypto,
    session: session,
    table: AppDatabase.imagesTable,
    aadTag: 'image',
    toJson: (i) => i.toJson(),
    fromJson: VaultImage.fromJson,
    idOf: (i) => i.id,
    updatedAtOf: (i) => i.updatedAt,
  );
}
