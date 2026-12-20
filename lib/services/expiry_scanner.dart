import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import 'expiry_date_parser.dart';

/// Reads text from a picture on the device (ML Kit, no network) and suggests
/// an expiry date. This is the only file that uses ML Kit: to drop OCR
/// (and several MB of APK size) delete this file, its button in
/// `image_details_sheet.dart` and the `google_mlkit_text_recognition` line in
/// pubspec.yaml.
class ExpiryScanner {
  /// Returns the detected expiry date, or null if none was found.
  Future<DateTime?> scan(Uint8List imageBytes) async {
    final text = await recognizeText(imageBytes);
    return ExpiryDateParser.bestExpiry(text);
  }

  Future<String> recognizeText(Uint8List imageBytes) async {
    // ML Kit reads from a file path, so the decrypted picture is written to
    // the app's private cache for a moment, then overwritten and deleted.
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/scan_${DateTime.now().microsecondsSinceEpoch}.tmp');
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      await file.writeAsBytes(imageBytes, flush: true);
      final result = await recognizer.processImage(InputImage.fromFilePath(file.path));
      return result.text;
    } finally {
      await recognizer.close();
      try {
        if (await file.exists()) {
          await file.writeAsBytes(Uint8List(imageBytes.length), flush: true);
          await file.delete();
        }
      } catch (_) {
        // Best effort clean-up.
      }
    }
  }
}
