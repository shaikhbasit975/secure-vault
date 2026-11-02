import 'package:sqflite/sqflite.dart';

import '../core/database/app_database.dart';
import '../core/database/encrypted_repository.dart';
import '../core/security/crypto_service.dart';
import '../core/security/vault_session.dart';
import '../models/credential.dart';
import '../models/note.dart';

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
