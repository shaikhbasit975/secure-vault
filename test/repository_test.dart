import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/database/app_database.dart';
import 'package:secure_vault/core/database/encrypted_repository.dart';
import 'package:secure_vault/core/security/crypto_service.dart';
import 'package:secure_vault/core/security/vault_session.dart';
import 'package:secure_vault/models/credential.dart';
import 'package:secure_vault/models/note.dart';
import 'package:secure_vault/repositories/vault_repositories.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Note _note(String id, String title, {DateTime? at}) {
  final time = at ?? DateTime(2026, 11, 1, 10);
  return Note(
    id: id,
    title: title,
    content: 'Content of $title',
    category: NoteCategory.banking,
    favorite: false,
    createdAt: time,
    updatedAt: time,
  );
}

void main() {
  sqfliteFfiInit();

  final crypto = CryptoService(iterations: 1000);
  late AppDatabase database;
  late VaultSession session;
  late EncryptedRepository<Note> notes;
  late EncryptedRepository<Credential> credentials;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    session = VaultSession()..attach(crypto.randomBytes(32));
    notes = createNotesRepository(db: database.db, crypto: crypto, session: session);
    credentials = createCredentialsRepository(
      db: database.db,
      crypto: crypto,
      session: session,
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('create, read, edit and delete a note', () async {
    await notes.upsert(_note('n1', 'Alpha'));
    expect((await notes.all()).single.title, 'Alpha');

    final edited = (await notes.all()).single.copyWith(
          title: 'Alpha v2',
          updatedAt: DateTime(2026, 11, 2),
        );
    await notes.upsert(edited);
    final afterEdit = await notes.all();
    expect(afterEdit, hasLength(1));
    expect(afterEdit.single.title, 'Alpha v2');

    await notes.delete('n1');
    expect(await notes.all(), isEmpty);
  });

  test('notes are returned newest first', () async {
    await notes.upsert(_note('old', 'Old', at: DateTime(2026, 1, 1)));
    await notes.upsert(_note('new', 'New', at: DateTime(2026, 6, 1)));
    expect((await notes.all()).map((n) => n.id), ['new', 'old']);
  });

  test('plain text never reaches the database', () async {
    await notes.upsert(_note('n1', 'MyVerySecretTitle'));
    final rows = await database.db.query(AppDatabase.notesTable);
    final stored = String.fromCharCodes(rows.single['payload'] as Uint8List);
    expect(stored.contains('MyVerySecretTitle'), isFalse);
    expect(stored.contains('Content of'), isFalse);
    expect(stored.contains('Banking'), isFalse);
  });

  test('password vault stores credentials encrypted', () async {
    final now = DateTime(2026, 11, 1);
    await credentials.upsert(Credential(
      id: 'c1',
      name: 'GitHub',
      username: 'dev@example.com',
      password: 'Sup3r-Secret-Pass!',
      url: 'https://github.com',
      description: '',
      createdAt: now,
      updatedAt: now,
    ));
    final loaded = (await credentials.all()).single;
    expect(loaded.password, 'Sup3r-Secret-Pass!');
    expect(loaded.username, 'dev@example.com');

    final rows = await database.db.query(AppDatabase.credentialsTable);
    final stored = String.fromCharCodes(rows.single['payload'] as Uint8List);
    expect(stored.contains('Sup3r-Secret-Pass!'), isFalse);
    expect(stored.contains('dev@example.com'), isFalse);
  });

  test('a locked vault cannot be read', () async {
    await notes.upsert(_note('n1', 'Alpha'));
    session.lock();
    expect(() => notes.all(), throwsA(isA<VaultLockedException>()));
  });

  test('records are unreadable with a different key', () async {
    await notes.upsert(_note('n1', 'Alpha'));
    session.attach(crypto.randomBytes(32));
    expect(await notes.all(), isEmpty);
  });

  test('a blob moved to another row id fails authentication', () async {
    await notes.upsert(_note('n1', 'Alpha'));
    await database.db.update(AppDatabase.notesTable, {'id': 'other'});
    expect(await notes.all(), isEmpty);
  });

  test('import merge keeps existing records, replace swaps them', () async {
    await notes.upsert(_note('a', 'Existing'));
    await notes.importAll([_note('a', 'Imported A'), _note('b', 'Imported B')],
        replace: false);
    final merged = await notes.all();
    expect(merged.length, 2);
    expect(merged.firstWhere((n) => n.id == 'a').title, 'Existing');

    await notes.importAll([_note('z', 'Only')], replace: true);
    expect((await notes.all()).map((n) => n.id), ['z']);
  });

  test('data survives closing and reopening the database file', () async {
    final dir = Directory.systemTemp.createTempSync('vault_test_');
    final path = '${dir.path}/persist.db';
    final key = crypto.randomBytes(32);
    final s = VaultSession()..attach(key);

    var db = await AppDatabase.open(path: path, factory: databaseFactoryFfi);
    var repo = createNotesRepository(db: db.db, crypto: crypto, session: s);
    await repo.upsert(_note('n1', 'Persistent'));
    await db.close();

    db = await AppDatabase.open(path: path, factory: databaseFactoryFfi);
    repo = createNotesRepository(db: db.db, crypto: crypto, session: s);
    expect((await repo.all()).single.title, 'Persistent');
    await db.close();
    dir.deleteSync(recursive: true);
  });

  test('stored payload is valid JSON only after decryption', () async {
    await notes.upsert(_note('n1', 'Alpha'));
    final rows = await database.db.query(AppDatabase.notesTable);
    final blob = rows.single['payload'] as Uint8List;
    expect(() => jsonDecode(utf8.decode(blob, allowMalformed: true)), throwsFormatException);
  });
}
