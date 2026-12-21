import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('upgrading from schema v1 adds the image tables and keeps old rows', () async {
    final dir = Directory.systemTemp.createTempSync('vault_migration_');
    final path = '${dir.path}/vault.db';

    // An installation of the previous app version (schema v1).
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final t in ['notes', 'credentials']) {
            await db.execute(
              'CREATE TABLE $t (id TEXT PRIMARY KEY NOT NULL, '
              'updated_at INTEGER NOT NULL, payload BLOB NOT NULL)',
            );
          }
        },
      ),
    );
    await old.execute("INSERT INTO notes (id, updated_at, payload) VALUES ('n1', 1, X'010203')");
    await old.close();

    // The new app version opens the same file.
    final upgraded = await AppDatabase.open(path: path, factory: databaseFactoryFfi);
    final tables = (await upgraded.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
        .map((r) => r['name'])
        .toSet();
    expect(tables, containsAll(['notes', 'credentials', 'folders', 'images']));
    final notes = await upgraded.db.rawQuery('SELECT id, updated_at FROM notes');
    expect(notes, hasLength(1));
    expect(notes.single['id'], 'n1');
    final version = await upgraded.db.rawQuery('PRAGMA user_version');
    expect(version.single.values.first, AppDatabase.schemaVersion);

    await upgraded.close();
    dir.deleteSync(recursive: true);
  });

  test('a fresh install gets every table', () async {
    final dir = Directory.systemTemp.createTempSync('vault_fresh_');
    final db = await AppDatabase.open(
      path: '${dir.path}/vault.db',
      factory: databaseFactoryFfi,
    );
    for (final table in AppDatabase.allTables) {
      expect(await db.db.query(table), isEmpty);
    }
    await db.close();
    dir.deleteSync(recursive: true);
  });
}
