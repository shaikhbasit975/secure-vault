import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../core/security/auto_lock_guard.dart';

class PickedImage {
  const PickedImage({
    required this.uri,
    required this.name,
    required this.mime,
    required this.size,
  });

  final String uri;
  final String name;
  final String mime;
  final int size;
}

/// Saves / opens files through the Android Storage Access Framework
/// (implemented in MainActivity.kt). No storage permission is required.
class FileChannelService {
  FileChannelService(this._guard);

  static const MethodChannel _channel = MethodChannel('securevault/files');
  final AutoLockGuard _guard;

  /// Returns true when the user picked a location and the file was written.
  Future<bool> saveText({required String suggestedName, required String text}) {
    return _guard.runSuspended(() async {
      final saved = await _channel.invokeMethod<bool>('saveText', {
        'name': suggestedName,
        'text': text,
      });
      return saved ?? false;
    });
  }

  /// Returns the file content, or null when the user cancelled.
  Future<String?> openText() {
    return _guard.runSuspended(() => _channel.invokeMethod<String>('openText'));
  }

  List<PickedImage> _toPicked(List<Map<Object?, Object?>>? list) {
    return [
      for (final item in list ?? const <Map<Object?, Object?>>[])
        PickedImage(
          uri: item['uri'] as String,
          name: (item['name'] as String?) ?? 'image',
          mime: (item['mime'] as String?) ?? 'image/*',
          size: (item['size'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  /// Lets the user choose one or more pictures (system picker).
  Future<List<PickedImage>> pickImages() {
    return _guard.runSuspended(() async {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>('pickImages');
      return _toPicked(list);
    });
  }

  /// Opens Google's on-device document scanner (camera, edge detection, crop,
  /// clean-up). Returns the scanned pages, or an empty list if cancelled.
  /// Throws [PlatformException] with code `scanner_unavailable` when the
  /// device has no Google Play services scanner.
  Future<List<PickedImage>> scanDocument({int pageLimit = 10}) {
    return _guard.runSuspended(() async {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'scanDocument',
        {'pageLimit': pageLimit},
      );
      return _toPicked(list);
    });
  }

  /// Overwrites and deletes a temporary file left by the scanner.
  Future<void> deletePicked(PickedImage image) async {
    await _channel.invokeMethod<void>('deleteUri', {'uri': image.uri});
  }

  /// Reads one picked picture. Done one at a time to keep memory low.
  Future<Uint8List> readPicked(PickedImage image) async {
    final bytes = await _channel.invokeMethod<Uint8List>('readUri', {'uri': image.uri});
    if (bytes == null) throw PlatformException(code: 'read_failed');
    return bytes;
  }

  /// Saves a (decrypted) copy of a picture where the user chooses.
  Future<bool> saveBytes({
    required String suggestedName,
    required String mime,
    required Uint8List bytes,
  }) {
    return _guard.runSuspended(() async {
      final saved = await _channel.invokeMethod<bool>('saveBytes', {
        'name': suggestedName,
        'mime': mime,
        'bytes': bytes,
      });
      return saved ?? false;
    });
  }
}
