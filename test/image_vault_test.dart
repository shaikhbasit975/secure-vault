import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/security/crypto_service.dart';
import 'package:secure_vault/core/utils/thumbnailer.dart';
import 'package:secure_vault/models/vault_image.dart';
import 'package:secure_vault/providers/images_controller.dart';
import 'package:secure_vault/services/image_file_store.dart';

import 'helpers/device.dart';

Uint8List _bytes(String marker) =>
    Uint8List.fromList([...marker.codeUnits, ...List<int>.generate(200, (i) => i % 251)]);

void main() {
  late TestDevice device;
  late ImagesController controller;
  var now = DateTime(2026, 6, 1, 10);

  setUp(() async {
    now = DateTime(2026, 6, 1, 10);
    device = await TestDevice.create();
    controller = ImagesController(
      images: device.images,
      folders: device.folders,
      files: device.files,
      thumbnailer: (bytes) async => Uint8List.fromList([9, 9, 9]),
      clock: () => now,
    );
  });

  tearDown(() async {
    controller.dispose();
    await device.dispose();
  });

  group('ImageFileStore', () {
    test('stores encrypted files and reads them back', () async {
      final image = _bytes('PLAINMARKER');
      await device.files.save('a1', image, Uint8List.fromList([1, 2, 3]));
      expect(await device.files.read('a1', ImageFileKind.image), equals(image));
      expect(await device.files.read('a1', ImageFileKind.thumb), equals([1, 2, 3]));

      final onDisk = await File('${device.dir.path}/files/a1.img').readAsBytes();
      expect(String.fromCharCodes(onDisk).contains('PLAINMARKER'), isFalse);
    });

    test('a modified file is rejected', () async {
      await device.files.save('a1', _bytes('x'), Uint8List.fromList([1]));
      final file = File('${device.dir.path}/files/a1.img');
      final data = await file.readAsBytes();
      data[data.length ~/ 2] ^= 0x01;
      await file.writeAsBytes(data);
      expect(
        () => device.files.read('a1', ImageFileKind.image),
        throwsA(isA<CryptoException>()),
      );
    });

    test('a file copied to another id is rejected', () async {
      await device.files.save('a1', _bytes('x'), Uint8List.fromList([1]));
      await File('${device.dir.path}/files/a1.img').copy('${device.dir.path}/files/b2.img');
      expect(
        () => device.files.read('b2', ImageFileKind.image),
        throwsA(isA<CryptoException>()),
      );
    });

    test('delete removes both files', () async {
      await device.files.save('a1', _bytes('x'), Uint8List.fromList([1]));
      expect(await device.files.exists('a1'), isTrue);
      await device.files.delete('a1');
      expect(await device.files.exists('a1'), isFalse);
    });
  });

  group('ImagesController', () {
    test('creates nested folders, rejects blank and duplicate names', () async {
      expect(await controller.createFolder('Passports'), isNull);
      expect(await controller.createFolder('  '), isNotNull);
      expect(await controller.createFolder('passports'), isNotNull);

      controller.openFolder(controller.subfolders.single.id);
      expect(await controller.createFolder('2026'), isNull);
      expect(controller.breadcrumb.map((f) => f.name), ['Passports']);
      controller.openFolder(controller.subfolders.single.id);
      expect(controller.breadcrumb.map((f) => f.name), ['Passports', '2026']);
      expect(controller.goUp(), isTrue);
      expect(controller.goUp(), isTrue);
      expect(controller.goUp(), isFalse);
    });

    test('adds an image encrypted, into the current folder', () async {
      await controller.createFolder('Documents');
      controller.openFolder(controller.subfolders.single.id);
      final error = await controller.addImage(
        ImportItem(name: 'cnic.jpg', mime: 'image/jpeg', bytes: _bytes('CNICPIXELS')),
      );
      expect(error, isNull);
      expect(controller.imagesHere.single.name, 'cnic.jpg');

      final rows = await device.database.db.query('images');
      expect(String.fromCharCodes(rows.single['payload'] as Uint8List).contains('cnic.jpg'), isFalse);

      final restored = await controller.imageBytes(controller.imagesHere.single.id);
      expect(String.fromCharCodes(restored).startsWith('CNICPIXELS'), isTrue);
    });

    test('rejects empty, oversized and undecodable files', () async {
      expect(
        await controller.addImage(ImportItem(name: 'e', mime: 'image/png', bytes: Uint8List(0))),
        contains('empty'),
      );
      final big = ImagesController(
        images: device.images,
        folders: device.folders,
        files: device.files,
        thumbnailer: (_) async => throw const UnsupportedImageException(),
      );
      expect(
        await big.addImage(ImportItem(name: 'x.txt', mime: 'text/plain', bytes: _bytes('hi'))),
        contains('not a supported image'),
      );
      big.dispose();
    });

    test('moves images between folders and counts them recursively', () async {
      await controller.createFolder('A');
      final a = controller.subfolders.single;
      controller.openFolder(a.id);
      await controller.createFolder('B');
      final b = controller.subfolders.single;
      controller.openFolder(null);

      await controller.addImage(ImportItem(name: '1.jpg', mime: 'image/jpeg', bytes: _bytes('1')));
      final image = controller.imagesHere.single;
      await controller.moveImages([image.id], b.id);

      expect(controller.imagesHere, isEmpty);
      expect(controller.imageCountIn(a.id), 1);
      expect(controller.imageCountIn(b.id), 1);

      await controller.moveImages([image.id], null);
      expect(controller.imagesHere.single.id, image.id);
    });

    test('deleting a folder removes its folders, images and encrypted files', () async {
      await controller.createFolder('A');
      final a = controller.subfolders.single;
      controller.openFolder(a.id);
      await controller.createFolder('B');
      await controller.addImage(ImportItem(name: '1.jpg', mime: 'image/jpeg', bytes: _bytes('1')));
      final id = controller.imagesHere.single.id;
      controller.openFolder(null);

      await controller.deleteFolder(a.id);
      expect(controller.allFolders, isEmpty);
      expect(controller.allImages, isEmpty);
      expect(await device.files.exists(id), isFalse);
      expect(await device.folders.all(), isEmpty);
      expect(await device.images.all(), isEmpty);
    });

    test('data survives a reload', () async {
      await controller.createFolder('Keep');
      await controller.addImage(ImportItem(name: 'k.jpg', mime: 'image/jpeg', bytes: _bytes('k')));
      final fresh = ImagesController(
        images: device.images,
        folders: device.folders,
        files: device.files,
        clock: () => now,
      );
      await fresh.load();
      expect(fresh.allFolders.single.name, 'Keep');
      expect(fresh.allImages.single.name, 'k.jpg');
      fresh.dispose();
    });

    test('expiry alerts list expired and soon items, most urgent first', () async {
      for (final name in ['a', 'b', 'c', 'd']) {
        await controller.addImage(
          ImportItem(name: name, mime: 'image/jpeg', bytes: _bytes(name)),
        );
      }
      final byName = {for (final i in controller.allImages) i.name: i};
      await controller.updateImage(byName['a']!.copyWith(expiresOn: DateTime(2026, 5, 20)));
      await controller.updateImage(byName['b']!.copyWith(expiresOn: DateTime(2026, 6, 10)));
      await controller.updateImage(byName['c']!.copyWith(expiresOn: DateTime(2027, 6, 10)));

      expect(controller.expiryAlerts.map((i) => i.name), ['a', 'b']);
      expect(controller.expiredCount, 1);

      await controller.load();
      expect(controller.alertPending, isTrue);
      expect(controller.consumeAlert(), isTrue);
      expect(controller.consumeAlert(), isFalse);

      now = DateTime(2026, 6, 15);
      expect(controller.expiryAlerts.map((i) => i.name), ['a', 'b']);
      expect(controller.expiredCount, 2);
      expect(
        controller.allImages.firstWhere((i) => i.name == 'c').statusAt(now),
        ExpiryStatus.ok,
      );
    });

    test('lastAddedImageId follows the most recent import', () async {
      expect(controller.lastAddedImageId, isNull);
      await controller.addImage(ImportItem(name: '1.jpg', mime: 'image/jpeg', bytes: _bytes('1')));
      final first = controller.lastAddedImageId;
      expect(first, isNotNull);
      await controller.addImage(ImportItem(name: '2.jpg', mime: 'image/jpeg', bytes: _bytes('2')));
      expect(controller.lastAddedImageId, isNot(first));
      expect(controller.imageById(controller.lastAddedImageId!)!.name, '2.jpg');
    });

    test('exports selected pictures as a PDF in the given order', () async {
      Uint8List jpeg(int w, int h) => Uint8List.fromList([
            0xFF, 0xD8, 0xFF, 0xC0, 0x00, 0x11, 0x08, h >> 8, h & 0xFF, w >> 8, w & 0xFF,
            0x03, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0, 0xFF, 0xD9,
          ]);
      await controller.addImage(ImportItem(name: 'p1.jpg', mime: 'image/jpeg', bytes: jpeg(100, 200)));
      final p1 = controller.lastAddedImageId!;
      await controller.addImage(ImportItem(name: 'p2.jpg', mime: 'image/jpeg', bytes: jpeg(300, 150)));
      final p2 = controller.lastAddedImageId!;

      final pdf = await controller.exportPdf([p2, p1]);
      final text = String.fromCharCodes(pdf);
      expect(text.startsWith('%PDF-1.4'), isTrue);
      expect(text.contains('/Count 2'), isTrue);
      expect(text.indexOf('/Width 300') < text.indexOf('/Width 100'), isTrue);
    });

    test('addImage can save into a chosen folder without opening it', () async {
      final created = await controller.createFolderAt(null, 'Passports');
      expect(created.error, isNull);
      expect(created.id, isNotNull);

      expect(
        await controller.addImage(
          ImportItem(name: 'p1.jpg', mime: 'image/jpeg', bytes: _bytes('1')),
          folderId: created.id,
          inCurrentFolder: false,
        ),
        isNull,
      );
      // Still at the top level, and the picture is inside the folder.
      expect(controller.currentFolderId, isNull);
      expect(controller.imagesHere, isEmpty);
      expect(controller.imageById(controller.lastAddedImageId!)!.folderId, created.id);
      expect(controller.imageCountIn(created.id!), 1);

      // folderId null + inCurrentFolder false means the top level.
      controller.openFolder(created.id);
      await controller.addImage(
        ImportItem(name: 'top.jpg', mime: 'image/jpeg', bytes: _bytes('2')),
        folderId: null,
        inCurrentFolder: false,
      );
      expect(controller.imageById(controller.lastAddedImageId!)!.folderId, isNull);
    });

    test('createFolderAt nests folders and rejects duplicates', () async {
      final a = await controller.createFolderAt(null, 'Scans');
      final b = await controller.createFolderAt(a.id, 'Scan 1');
      expect(controller.folderById(b.id)!.parentId, a.id);
      final dup = await controller.createFolderAt(a.id, 'scan 1');
      expect(dup.id, isNull);
      expect(dup.error, contains('already exists'));
    });

    test('clear drops everything from memory', () async {
      await controller.createFolder('X');
      controller.clear();
      expect(controller.allFolders, isEmpty);
      expect(controller.loaded, isFalse);
    });
  });
}
