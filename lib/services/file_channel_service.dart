import 'package:flutter/services.dart';

import '../core/security/auto_lock_guard.dart';

/// Saves / opens a text file through the Android Storage Access Framework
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
}
