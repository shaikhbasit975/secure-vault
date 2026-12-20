import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_vault/core/utils/pdf_builder.dart';

/// Smallest byte sequence the PDF builder treats as a JPEG: it only needs the
/// header with the picture size (it is never decoded in these tests).
Uint8List fakeJpeg(int width, int height, {int components = 3, List<int> before = const []}) {
  final sofLength = 8 + 3 * components;
  return Uint8List.fromList([
    0xFF, 0xD8,
    ...before,
    0xFF, 0xC0, 0x00, sofLength, 0x08,
    height >> 8, height & 0xFF, width >> 8, width & 0xFF,
    components,
    for (var c = 1; c <= components; c++) ...[c, 0x11, 0x00],
    0xFF, 0xD9,
  ]);
}

/// EXIF APP1 segment (big-endian TIFF) holding the Orientation tag.
List<int> exifSegment(int orientation) {
  final tiff = [
    0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // header, IFD0 at 8
    0x00, 0x01, // one entry
    0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // tag 0x0112, SHORT, count 1
    0x00, orientation, 0x00, 0x00, // value
    0x00, 0x00, 0x00, 0x00, // next IFD
  ];
  final body = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00, ...tiff];
  final length = body.length + 2;
  return [0xFF, 0xE1, length >> 8, length & 0xFF, ...body];
}

void main() {
  group('JPEG parsing', () {
    test('reads width, height and colour components', () {
      final info = PdfBuilder.parseJpeg(fakeJpeg(640, 480))!;
      expect(info.width, 640);
      expect(info.height, 480);
      expect(info.components, 3);
      expect(info.isJpeg, isTrue);
      expect(PdfBuilder.parseJpeg(fakeJpeg(10, 20, components: 1))!.components, 1);
    });

    test('rejects data that is not a JPEG', () {
      expect(PdfBuilder.parseJpeg(Uint8List.fromList([1, 2, 3, 4, 5, 6])), isNull);
      expect(PdfBuilder.parseJpeg(Uint8List(0)), isNull);
    });

    test('finds the size even after an EXIF segment', () {
      final info = PdfBuilder.parseJpeg(fakeJpeg(300, 200, before: exifSegment(1)))!;
      expect(info.width, 300);
      expect(info.height, 200);
    });

    test('reads the EXIF orientation', () {
      expect(PdfBuilder.exifOrientation(fakeJpeg(3, 3, before: exifSegment(6))), 6);
      expect(PdfBuilder.exifOrientation(fakeJpeg(3, 3, before: exifSegment(1))), 1);
      expect(PdfBuilder.exifOrientation(fakeJpeg(3, 3)), isNull);
    });

    test('a plain JPEG is embedded without re-encoding', () async {
      final bytes = fakeJpeg(800, 1000);
      final image = await PdfBuilder.fromImageBytes(bytes);
      expect(image.isJpeg, isTrue);
      expect(image.data, same(bytes));
    });
  });

  group('PdfBuilder.build', () {
    final pages = [
      PdfBuilder.parseJpeg(fakeJpeg(600, 800))!,
      PdfBuilder.parseJpeg(fakeJpeg(1000, 500, components: 1))!,
    ];

    test('produces a structurally valid PDF', () {
      final bytes = PdfBuilder.build(pages);
      final text = latin1.decode(bytes);

      expect(text.startsWith('%PDF-1.4'), isTrue);
      expect(text.trimRight().endsWith('%%EOF'), isTrue);
      expect(text.contains('/Count 2'), isTrue);
      expect(text.contains('/Width 600'), isTrue);
      expect(text.contains('/Filter /DCTDecode'), isTrue);
      expect(text.contains('/DeviceGray'), isTrue);
      // Page height follows the picture: 595 * 800 / 600 = 793.33
      expect(text.contains('/MediaBox [0 0 595.00 793.33]'), isTrue);
      expect(text.contains('/MediaBox [0 0 595.00 297.50]'), isTrue);
    });

    test('every cross-reference offset points at its object', () {
      final bytes = PdfBuilder.build(pages);
      final text = latin1.decode(bytes); // latin1 keeps byte offsets 1:1

      final startXref = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(text)!.group(1)!);
      expect(text.substring(startXref).startsWith('xref\n'), isTrue);

      final entries = RegExp(r'(\d{10}) (\d{5}) ([nf]) \n')
          .allMatches(text.substring(startXref))
          .toList();
      final objectCount = 2 + 3 * pages.length; // catalog + pages + 3 per page
      expect(entries.length, objectCount + 1); // plus the free entry

      for (var n = 1; n <= objectCount; n++) {
        final offset = int.parse(entries[n].group(1)!);
        expect(text.substring(offset).startsWith('$n 0 obj'), isTrue, reason: 'object $n');
      }
      expect(text.contains('/Size ${objectCount + 1}'), isTrue);
    });

    test('rejects an empty document', () {
      expect(() => PdfBuilder.build(const []), throwsArgumentError);
    });
  });
}
