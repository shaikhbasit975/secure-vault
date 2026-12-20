import 'dart:typed_data';
import 'dart:ui' as ui;

class UnsupportedImageException implements Exception {
  const UnsupportedImageException();

  @override
  String toString() => 'This file is not a supported image.';
}

/// Decodes [bytes] at a reduced size and returns a PNG thumbnail. Also acts
/// as validation: files that cannot be decoded are rejected.
Future<Uint8List> makeThumbnail(Uint8List bytes, {int width = 360}) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: width);
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw const UnsupportedImageException();
        return Uint8List.view(data.buffer, data.offsetInBytes, data.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } on UnsupportedImageException {
    rethrow;
  } catch (_) {
    throw const UnsupportedImageException();
  }
}
