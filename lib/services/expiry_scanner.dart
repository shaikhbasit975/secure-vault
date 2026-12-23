import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'expiry_date_parser.dart';

/// Reads text from a picture and suggests an expiry date.
///
/// OCR runs natively (MainActivity.kt) with Google's *unbundled* ML Kit text
/// recognition: the model lives in Google Play services, not in this APK, so
/// it adds almost nothing to the app size. It works on the device; the picture
/// is passed in memory and never written to disk.
///
/// To remove OCR: delete this file, the "Read from picture" button in
/// `image_details_sheet.dart`, and the `recognizeText` handler in MainActivity.kt.
class ExpiryScanner {
  static const MethodChannel _channel = MethodChannel('securevault/files');

  /// Returns the detected expiry date, or null if none was found.
  /// Throws [PlatformException] (code `ocr_failed`) when text recognition is
  /// not available yet, for example while Play services still downloads it.
  Future<DateTime?> scan(Uint8List imageBytes) async {
    final text = await recognizeText(imageBytes);
    return ExpiryDateParser.bestExpiry(text);
  }

  Future<String> recognizeText(Uint8List imageBytes) async {
    final text = await _channel.invokeMethod<String>('recognizeText', {'bytes': imageBytes});
    return text ?? '';
  }
}
