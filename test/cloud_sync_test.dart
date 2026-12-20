import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/security/auth_service.dart';
import 'package:secure_vault/models/note.dart';
import 'package:secure_vault/models/vault_folder.dart';
import 'package:secure_vault/models/vault_image.dart';
import 'package:secure_vault/providers/cloud_controller.dart';
import 'package:secure_vault/services/cloud_storage.dart';
import 'package:secure_vault/services/image_file_store.dart';

import 'helpers/device.dart';
import 'helpers/fakes.dart';

final _t = DateTime(2026, 6, 1, 9);

Note _note(String id, String title) => Note(
      id: id,
      title: title,
      content: 'body of $title',
      category: 'Work',
      favorite: false,
      createdAt: _t,
      updatedAt: _t,
    );

VaultImage _imageMeta(String id, {DateTime? expiry}) => VaultImage(
      id: id,
      folderId: 'f1',
      name: 'passport.jpg',
      mime: 'image/jpeg',
      sizeBytes: 4,
      createdAt: _t,
      updatedAt: _t,
      expiresOn: expiry,
    );

Future<void> _addImage(TestDevice d, String id, List<int> bytes, {DateTime? expiry}) async {
  await d.files.save(id, Uint8List.fromList(bytes), Uint8List.fromList([7, 7]));
  await d.images.upsert(_imageMeta(id, expiry: expiry));
}

void main() {
  group('CloudSyncService', () {
    late TestDevice phoneA;
    late TestDevice phoneB;
    late InMemoryCloudStorage cloud;

    setUp(() async {
      cloud = InMemoryCloudStorage();
      phoneA = await TestDevice.create();
      phoneB = await TestDevice.create();
    });

    tearDown(() async {
      await phoneA.dispose();
      await phoneB.dispose();
    });

    test('backup from one phone restores on a new phone', () async {
      await phoneA.notes.upsert(_note('n1', 'Wi-Fi'));
      await phoneA.folders.upsert(VaultFolder(
        id: 'f1',
        name: 'Documents',
        parentId: null,
        createdAt: _t,
        updatedAt: _t,
      ));
      await _addImage(phoneA, 'img1', [1, 2, 3, 4], expiry: DateTime(2029, 5, 12));

      final syncA = phoneA.sync(cloud);
      await syncA.uploadKeyfile(phoneA.key, 'correct horse');
      await syncA.backup();

      // New phone: only Google + the passphrase are available.
      final syncB = phoneB.sync(cloud);
      expect(await syncB.hasBackup(), isTrue);
      final recoveredKey = await syncB.openRemoteKeyfile('correct horse');
      expect(recoveredKey, equals(phoneA.key));

      final stats = await syncB.restore();
      expect(stats.notes, 1);
      expect(stats.folders, 1);
      expect(stats.images, 1);
      expect(stats.skippedImages, 0);

      phoneB.session.attach(recoveredKey);
      expect((await phoneB.notes.all()).single.title, 'Wi-Fi');
      expect((await phoneB.folders.all()).single.name, 'Documents');
      expect((await phoneB.images.all()).single.expiresOn, DateTime(2029, 5, 12));
      expect(
        await phoneB.files.read('img1', ImageFileKind.image),
        equals([1, 2, 3, 4]),
      );
    });

    test('nothing readable is uploaded', () async {
      await phoneA.notes.upsert(_note('n1', 'TopSecretTitle'));
      await _addImage(phoneA, 'img1', 'PIXELS-MARKER'.codeUnits);
      final sync = phoneA.sync(cloud);
      await sync.uploadKeyfile(phoneA.key, 'correct horse');
      await sync.backup();

      expect(cloud.data.keys, containsAll(['keyfile.json', 'data.json', 'img_img1.bin', 'thm_img1.bin']));
      for (final bytes in cloud.data.values) {
        final text = String.fromCharCodes(bytes);
        expect(text.contains('TopSecretTitle'), isFalse);
        expect(text.contains('PIXELS-MARKER'), isFalse);
        expect(text.contains('passport.jpg'), isFalse);
      }
    });

    test('a wrong backup passphrase is rejected', () async {
      final sync = phoneA.sync(cloud);
      await sync.uploadKeyfile(phoneA.key, 'correct horse');
      expect(
        () => phoneB.sync(cloud).openRemoteKeyfile('wrong horse'),
        throwsA(isA<CloudException>()),
      );
    });

    test('a second backup uploads only new pictures and removes deleted ones', () async {
      await _addImage(phoneA, 'img1', [1, 1, 1]);
      final sync = phoneA.sync(cloud);
      await sync.uploadKeyfile(phoneA.key, 'correct horse');
      final first = await sync.backup();
      expect(first.uploadedFiles, 3); // 2 picture files + data.json

      await _addImage(phoneA, 'img2', [2, 2, 2]);
      final second = await sync.backup();
      expect(second.uploadedFiles, 3); // only img2 (2 files) + data.json

      await phoneA.images.delete('img1');
      await phoneA.files.delete('img1');
      await sync.backup();
      expect(cloud.data.containsKey('img_img1.bin'), isFalse);
      expect(cloud.data.containsKey('thm_img1.bin'), isFalse);
      expect(cloud.data.containsKey('img_img2.bin'), isTrue);
    });

    test('restore skips pictures that are missing in the cloud', () async {
      await _addImage(phoneA, 'img1', [1, 1, 1]);
      final sync = phoneA.sync(cloud);
      await sync.uploadKeyfile(phoneA.key, 'correct horse');
      await sync.backup();
      cloud.data.remove('img_img1.bin');

      final stats = await phoneB.sync(cloud).restore();
      expect(stats.images, 0);
      expect(stats.skippedImages, 1);
      phoneB.session.attach(phoneA.key);
      expect(await phoneB.images.all(), isEmpty);
    });

    test('a damaged backup is reported, not crashed on', () async {
      cloud.data['data.json'] = Uint8List.fromList('not json'.codeUnits);
      expect(() => phoneB.sync(cloud).restore(), throwsA(isA<CloudException>()));
    });

    test('deleteAllRemote empties the cloud folder', () async {
      final sync = phoneA.sync(cloud);
      await sync.uploadKeyfile(phoneA.key, 'correct horse');
      await sync.backup();
      await sync.deleteAllRemote();
      expect(cloud.data, isEmpty);
    });
  });

  group('Forgot PIN with Google (CloudController)', () {
    late TestDevice phone;
    late InMemoryCloudStorage cloud;
    late MemorySecureStore store;
    late AuthService auth;
    late FakeGoogleAccount google;
    late CloudController controller;
    late Uint8List dek;

    setUp(() async {
      cloud = InMemoryCloudStorage();
      store = MemorySecureStore();
      auth = AuthService(store: store, crypto: testCrypto);
      dek = await auth.createVault('482913');
      phone = await TestDevice.create(key: Uint8List.fromList(dek));
      google = FakeGoogleAccount('me@gmail.com');
      controller = CloudController(
        store: store,
        google: google,
        sync: phone.sync(cloud),
        auth: auth,
        session: phone.session,
        autoBackupDelay: const Duration(milliseconds: 10),
      );
      await phone.notes.upsert(_note('n1', 'Keep me'));
    });

    tearDown(() async {
      controller.dispose();
      await phone.dispose();
    });

    test('connect, set up protection, then reset the PIN through Google', () async {
      expect(await controller.connect(), isNull);
      expect(controller.email, 'me@gmail.com');

      expect(await controller.enableProtection('correct horse'), isNull);
      expect(controller.recoveryEnabled, isTrue);
      expect(controller.settings.lastBackup, isNotNull);
      expect(cloud.data.keys, containsAll(['recovery.json', 'keyfile.json', 'data.json']));

      // The user forgets the PIN and signs in with the same Google account.
      final recovered = await controller.recoverVaultKey();
      expect(recovered, equals(dek));

      await auth.installVault('907315', recovered);
      expect((await auth.unlock('482913')).status, UnlockStatus.wrongPin);
      final unlocked = await auth.unlock('907315');
      expect(unlocked.status, UnlockStatus.success);
      expect(unlocked.key, equals(dek));
    });

    test('a different Google account cannot reset the PIN', () async {
      await controller.connect();
      await controller.enableProtection('correct horse');
      google.email = 'thief@gmail.com';
      expect(() => controller.recoverVaultKey(), throwsA(isA<CloudException>()));
    });

    test('the recovery key alone (without the phone) opens nothing', () async {
      await controller.connect();
      await controller.enableProtection('correct horse');
      // What someone with only the Google account can get: the recovery key.
      final cloudHalf = await phone.sync(cloud).fetchRecoveryKey('me@gmail.com');
      // A different phone never had the locally wrapped vault key.
      final other = AuthService(store: MemorySecureStore(), crypto: testCrypto);
      expect(await other.recoverDek(cloudHalf), isNull);
      // And the recovery key is not the vault key itself.
      expect(cloudHalf, isNot(equals(dek)));
    });

    test('without the Google half, the phone half is useless', () async {
      await controller.connect();
      await controller.enableProtection('correct horse');
      expect(await auth.recoverDek(testCrypto.randomBytes(32)), isNull);
    });

    test('recovery cannot be used unless it was set up', () async {
      await controller.connect();
      expect(() => controller.recoverVaultKey(), throwsA(isA<CloudException>()));
    });

    test('turning recovery off removes both halves', () async {
      await controller.connect();
      await controller.enableProtection('correct horse');
      expect(await controller.disableRecovery(), isNull);
      expect(controller.recoveryEnabled, isFalse);
      expect(cloud.data.containsKey('recovery.json'), isFalse);
      expect(await auth.hasRecovery(), isFalse);
    });

    test('disconnect with delete removes the cloud copy', () async {
      await controller.connect();
      await controller.enableProtection('correct horse');
      expect(await controller.disconnect(deleteCloudData: true), isNull);
      expect(controller.connected, isFalse);
      expect(cloud.data, isEmpty);
      expect(await auth.hasRecovery(), isFalse);
    });

    test('automatic backup runs shortly after a change', () async {
      await controller.connect();
      await controller.enableProtection('correct horse');
      await controller.setAutoBackup(true);
      await phone.notes.upsert(_note('n2', 'Second note'));
      controller.requestAutoBackup();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final data = jsonDecode(utf8.decode(cloud.data['data.json']!)) as Map<String, dynamic>;
      final noteRows = (data['tables'] as Map<String, dynamic>)['notes'] as List<dynamic>;
      expect(noteRows, hasLength(2));
    });

    test('enabling protection needs an unlocked vault', () async {
      await controller.connect();
      phone.session.lock();
      expect(await controller.enableProtection('correct horse'), contains('Unlock'));
    });
  });
}
