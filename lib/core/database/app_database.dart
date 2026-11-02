import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local SQLite database. Only opaque encrypted payloads (plus an id and a
/// timestamp used for ordering) are stored: no titles, no content, no
/// categories, nothing that could be searched in plain text.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const schemaVersion = 1;
  static const fileName = 'vault.db';
  static const notesTable = 'notes';
  static const credentialsTable = 'credentials';

  /// Migration steps keyed by the schema version they upgrade *to*.
  /// Version 1 is created by [_onCreate]; add `2: (db) async {...}` etc. here
  /// when the schema changes. Existing installs then upgrade step by step.
  static final Map<int, Future<void> Function(Database db)> _migrations = {};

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

  static Future<void> _onCreate(Database db, int version) async {
    for (final table in [notesTable, credentialsTable]) {
      await db.execute(
        'CREATE TABLE $table ('
        'id TEXT PRIMARY KEY NOT NULL, '
        'updated_at INTEGER NOT NULL, '
        'payload BLOB NOT NULL)',
      );
      await db.execute('CREATE INDEX idx_${table}_updated ON $table (updated_at)');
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
