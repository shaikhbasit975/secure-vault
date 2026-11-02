import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/security/crypto_service.dart';
import 'package:secure_vault/models/credential.dart';
import 'package:secure_vault/models/note.dart';
import 'package:secure_vault/services/backup_service.dart';

void main() {
  final backup = BackupService(CryptoService(iterations: 1000), iterations: 1000);
  final time = DateTime(2026, 11, 1, 9, 30);
  final notes = [
    Note(
      id: 'n1',
      title: 'Wi-Fi',
      content: 'router password',
      category: 'Home',
      favorite: true,
      createdAt: time,
      updatedAt: time,
    ),
  ];
  final credentials = [
    Credential(
      id: 'c1',
      name: 'Bank',
      username: 'me',
      password: 'p@ss',
      url: 'bank.example',
      description: 'main',
      createdAt: time,
      updatedAt: time,
    ),
  ];

  test('export then import restores everything', () async {
    final file = await backup.export(
      password: 'correct horse',
      notes: notes,
      credentials: credentials,
    );
    final restored = await backup.import(password: 'correct horse', fileContent: file);
    expect(restored.notes.single.title, 'Wi-Fi');
    expect(restored.notes.single.category, 'Home');
    expect(restored.notes.single.favorite, isTrue);
    expect(restored.credentials.single.password, 'p@ss');
  });

  test('the backup file contains no readable data', () async {
    final file = await backup.export(
      password: 'correct horse',
      notes: notes,
      credentials: credentials,
    );
    expect(file.contains('router password'), isFalse);
    expect(file.contains('p@ss'), isFalse);
  });

  test('a wrong password is rejected', () async {
    final file = await backup.export(password: 'correct horse', notes: notes, credentials: credentials);
    expect(
      () => backup.import(password: 'wrong password', fileContent: file),
      throwsA(isA<BackupException>()),
    );
  });

  test('a modified backup fails the integrity check', () async {
    final file = await backup.export(password: 'correct horse', notes: notes, credentials: credentials);
    final json = jsonDecode(file) as Map<String, dynamic>;
    final data = base64Decode(json['data'] as String);
    data[data.length ~/ 2] ^= 0x01;
    json['data'] = base64Encode(data);
    expect(
      () => backup.import(password: 'correct horse', fileContent: jsonEncode(json)),
      throwsA(isA<BackupException>()),
    );
  });

  test('a changed iteration count fails the integrity check', () async {
    final file = await backup.export(password: 'correct horse', notes: notes, credentials: credentials);
    final json = jsonDecode(file) as Map<String, dynamic>;
    json['iter'] = 1001;
    expect(
      () => backup.import(password: 'correct horse', fileContent: jsonEncode(json)),
      throwsA(isA<BackupException>()),
    );
  });

  test('files that are not backups are rejected', () async {
    expect(
      () => backup.import(password: 'x', fileContent: 'hello'),
      throwsA(isA<BackupException>()),
    );
    expect(
      () => backup.import(password: 'x', fileContent: '{"format":"other"}'),
      throwsA(isA<BackupException>()),
    );
  });
}
