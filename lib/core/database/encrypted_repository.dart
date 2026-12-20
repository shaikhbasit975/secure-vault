import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../security/crypto_service.dart';
import '../security/vault_session.dart';

/// One stored row exactly as it sits in the database (still encrypted).
class RawRow {
  const RawRow({required this.id, required this.updatedAt, required this.payload});
  final String id;
  final int updatedAt;
  final Uint8List payload;
}

/// Generic repository storing each record as one AES-256-GCM encrypted blob.
///
/// The record id is bound to the ciphertext as authenticated data, so a blob
/// copied onto another row fails authentication. Records are decrypted in
/// memory only, which is why search runs over decrypted objects and nothing
/// readable ever reaches an SQL index.
class EncryptedRepository<T> {
  EncryptedRepository({
    required this.db,
    required this.crypto,
    required this.session,
    required this.table,
    required this.aadTag,
    required this.toJson,
    required this.fromJson,
    required this.idOf,
    required this.updatedAtOf,
  });

  final Database db;
  final CryptoService crypto;
  final VaultSession session;
  final String table;
  final String aadTag;
  final Map<String, dynamic> Function(T item) toJson;
  final T Function(Map<String, dynamic> json) fromJson;
  final String Function(T item) idOf;
  final DateTime Function(T item) updatedAtOf;

  List<int> _aad(String id) => utf8.encode('securevault:$aadTag:$id');

  Future<Uint8List> _seal(Uint8List key, T item) {
    final clear = utf8.encode(jsonEncode(toJson(item)));
    return crypto.encrypt(key, clear, aad: _aad(idOf(item)));
  }

  /// All records, newest first. Records that fail authentication (corrupted or
  /// tampered rows) are skipped instead of breaking the whole list.
  Future<List<T>> all() async {
    final key = session.key;
    final rows = await db.query(
      table,
      columns: ['id', 'payload'],
      orderBy: 'updated_at DESC',
    );
    final items = <T>[];
    for (final row in rows) {
      final id = row['id'] as String;
      final blob = row['payload'] as Uint8List;
      try {
        final clear = await crypto.decrypt(key, blob, aad: _aad(id));
        final json = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
        items.add(fromJson(json));
      } catch (_) {
        continue;
      }
    }
    return items;
  }

  Future<void> upsert(T item) async {
    final blob = await _seal(session.key, item);
    await db.insert(
      table,
      {
        'id': idOf(item),
        'updated_at': updatedAtOf(item).millisecondsSinceEpoch,
        'payload': blob,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String id) async {
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAll() async {
    await db.delete(table);
  }

  /// Imports [items]. With [replace] the table is emptied first; otherwise
  /// records whose id already exists are kept untouched (merge).
  Future<void> importAll(List<T> items, {required bool replace}) async {
    final key = session.key;
    final prepared = <Map<String, Object?>>[];
    for (final item in items) {
      prepared.add({
        'id': idOf(item),
        'updated_at': updatedAtOf(item).millisecondsSinceEpoch,
        'payload': await _seal(key, item),
      });
    }
    final existing = replace
        ? <String>{}
        : (await db.query(table, columns: ['id']))
            .map((row) => row['id'] as String)
            .toSet();
    await db.transaction((txn) async {
      if (replace) await txn.delete(table);
      final batch = txn.batch();
      for (final row in prepared) {
        if (existing.contains(row['id'])) continue;
        batch.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  /// Encrypted rows as stored. Used for cloud backup: the data never needs to
  /// be decrypted to be copied, and rows stay portable because they are bound
  /// only to the vault key and their id.
  Future<List<RawRow>> rawRows() async {
    final rows = await db.query(table, columns: ['id', 'updated_at', 'payload']);
    return [
      for (final row in rows)
        RawRow(
          id: row['id'] as String,
          updatedAt: row['updated_at'] as int,
          payload: row['payload'] as Uint8List,
        ),
    ];
  }

  Future<void> replaceRaw(List<RawRow> rows) async {
    await db.transaction((txn) async {
      await txn.delete(table);
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert(
          table,
          {'id': row.id, 'updated_at': row.updatedAt, 'payload': row.payload},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }
}
