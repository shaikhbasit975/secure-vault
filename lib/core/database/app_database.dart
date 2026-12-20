import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local SQLite database. Only opaque encrypted payloads (plus an id and a
/// timestamp used for ordering) are stored: no titles, no content, no
/// categories, nothing that could be searched in plain text.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const schemaVersion = 2;
  static const fileName = 'vault.db';
  static const notesTable = 'notes';
  static const credentialsTable = 'credentials';
  static const foldersTable = 'folders';
  static const imagesTable = 'images';
  static const allTables = [notesTable, credentialsTable, foldersTable, imagesTable];

  /// Migration steps keyed by the schema version they upgrade *to*.
  /// A fresh install runs [_onCreate] (latest schema). Existing installs run
  /// every step between their version and the current one.
  /// v2 adds the image vault tables (folders, images).
  static final Map<int, Future<void> Function(Database db)> _migrations = {
    2: (db) async {
      await _createTable(db, foldersTable);
      await _createTable(db, imagesTable);
    },
  };

  static Future<AppDatabase> open({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final resolved = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      resolved,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        onOpen: (db) async {
          // Overwrite deleted content with zeros so it cannot be recovered.
          await db.rawQuery('PRAGMA secure_delete = ON');
        },
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _createTable(Database db, String table) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS $table ('
      'id TEXT PRIMARY KEY NOT NULL, '
      'updated_at INTEGER NOT NULL, '
      'payload BLOB NOT NULL)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_${table}_updated ON $table (updated_at)',
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    for (final table in allTables) {
      await _createTable(db, table);
    }
  }

  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    for (var v = oldVersion + 1; v <= newVersion; v++) {
      final step = _migrations[v];
      if (step != null) await step(db);
    }
  }

  Future<void> close() => db.close();
}
