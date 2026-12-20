import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// One page of a PDF: a picture that fills the whole page.
class PdfImage {
  const PdfImage({
    required this.width,
    required this.height,
    required this.data,
    required this.isJpeg,
    this.components = 3,
  });

  final int width;
  final int height;

  /// Raw JPEG file bytes ([isJpeg]) or zlib-compressed RGB pixels.
  final Uint8List data;
  final bool isJpeg;
  final int components;
}

/// Minimal PDF writer (no dependencies): one picture per page.
///
/// JPEG files (what the document scanner produces) are embedded as they are,
/// so the PDF is not bigger than the pictures. Other formats, and JPEGs with
/// an EXIF rotation, are decoded and embedded as compressed RGB.
class PdfBuilder {
  PdfBuilder._();

  static const pageWidth = 595.0; // A4 width in points

  /// Reads size and colour components from a JPEG, or null if it is not one.
  static PdfImage? parseJpeg(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2;
    while (i + 9 < b.length) {
      if (b[i] != 0xFF) {
        i++;
        continue;
      }
      final marker = b[i + 1];
      if (marker == 0xFF) {
        i++;
        continue;
      }
      if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
        i += 2;
        continue;
      }
      final length = (b[i + 2] << 8) | b[i + 3];
      if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
        final height = (b[i + 5] << 8) | b[i + 6];
        final width = (b[i + 7] << 8) | b[i + 8];
        final components = b[i + 9];
        if (width == 0 || height == 0) return null;
        return PdfImage(
          width: width,
          height: height,
          data: b,
          isJpeg: true,
          components: components,
        );
      }
      if (marker == 0xDA) return null; // start of scan: no size found
      i += 2 + length;
    }
    return null;
  }

  /// EXIF orientation (1-8) of a JPEG, or null when there is none.
  static int? exifOrientation(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2;
    while (i + 4 < b.length) {
      if (b[i] != 0xFF) return null;
      final marker = b[i + 1];
      if (marker == 0xDA || marker == 0xD9) return null;
      final length = (b[i + 2] << 8) | b[i + 3];
      if (marker == 0xE1 && i + 10 < b.length) {
        final isExif = b[i + 4] == 0x45 && b[i + 5] == 0x78 && b[i + 6] == 0x69 &&
            b[i + 7] == 0x66 && b[i + 8] == 0 && b[i + 9] == 0;
        if (isExif) return _readOrientation(b, i + 10);
      }
      i += 2 + length;
    }
    return null;
  }

  static int? _readOrientation(Uint8List b, int tiff) {
    if (tiff + 8 > b.length) return null;
    final little = b[tiff] == 0x49;
    int u16(int o) => little ? b[o] | (b[o + 1] << 8) : (b[o] << 8) | b[o + 1];
    int u32(int o) => little
        ? b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)
        : (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
    if (u16(tiff + 2) != 42) return null;
    final ifd = tiff + u32(tiff + 4);
    if (ifd + 2 > b.length) return null;
    final count = u16(ifd);
    for (var n = 0; n < count; n++) {
      final entry = ifd + 2 + n * 12;
      if (entry + 12 > b.length) return null;
      if (u16(entry) == 0x0112) return u16(entry + 8);
    }
    return null;
  }

  /// Prepares one stored picture for the PDF.
  static Future<PdfImage> fromImageBytes(Uint8List bytes) async {
    final jpeg = parseJpeg(bytes);
    if (jpeg != null && (jpeg.components == 1 || jpeg.components == 3)) {
      final orientation = exifOrientation(bytes);
      if (orientation == null || orientation == 1) return jpeg;
    }
    return _decode(bytes);
  }

  static Future<PdfImage> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1600);
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) throw const FormatException('Could not decode the image');
        final rgba = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        final rgb = Uint8List(image.width * image.height * 3);
        var j = 0;
        for (var i = 0; i + 3 < rgba.length; i += 4) {
          final a = rgba[i + 3];
          if (a == 255) {
            rgb[j++] = rgba[i];
            rgb[j++] = rgba[i + 1];
            rgb[j++] = rgba[i + 2];
          } else {
            // Transparent pixels are drawn on white.
            rgb[j++] = (rgba[i] * a + 255 * (255 - a)) ~/ 255;
            rgb[j++] = (rgba[i + 1] * a + 255 * (255 - a)) ~/ 255;
            rgb[j++] = (rgba[i + 2] * a + 255 * (255 - a)) ~/ 255;
          }
        }
        return PdfImage(
          width: image.width,
          height: image.height,
          data: Uint8List.fromList(zlib.encode(rgb)),
          isJpeg: false,
        );
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  /// Builds the PDF file. Page height follows each picture's aspect ratio.
  static Uint8List build(List<PdfImage> pages) {
    if (pages.isEmpty) throw ArgumentError('A PDF needs at least one page');
    final out = BytesBuilder(copy: false);
    final offsets = <int>[];
    var length = 0;

    void write(List<int> bytes) {
      out.add(bytes);
      length += bytes.length;
    }

    void writeText(String text) => write(latin1.encode(text));

    void startObject(int number) {
      offsets.add(length);
      assert(offsets.length == number);
      writeText('$number 0 obj\n');
    }

    writeText('%PDF-1.4\n');
    write(const [0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);

    final kids = [for (var i = 0; i < pages.length; i++) '${3 + 3 * i} 0 R'].join(' ');
    startObject(1);
    writeText('<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
    startObject(2);
    writeText('<< /Type /Pages /Kids [$kids] /Count ${pages.length} >>\nendobj\n');

    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      final w = pageWidth.toStringAsFixed(2);
      final h = (pageWidth * page.height / page.width).toStringAsFixed(2);
      final pageNo = 3 + 3 * i;
      final contentNo = pageNo + 1;
      final imageNo = pageNo + 2;

      startObject(pageNo);
      writeText('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] '
          '/Resources << /XObject << /Im0 $imageNo 0 R >> >> '
          '/Contents $contentNo 0 R >>\nendobj\n');

      final content = 'q $w 0 0 $h 0 0 cm /Im0 Do Q';
      startObject(contentNo);
      writeText('<< /Length ${content.length} >>\nstream\n$content\nendstream\nendobj\n');

      final colorSpace = page.isJpeg && page.components == 1 ? '/DeviceGray' : '/DeviceRGB';
      final filter = page.isJpeg ? '/DCTDecode' : '/FlateDecode';
      startObject(imageNo);
      writeText('<< /Type /XObject /Subtype /Image /Width ${page.width} '
          '/Height ${page.height} /ColorSpace $colorSpace /BitsPerComponent 8 '
          '/Filter $filter /Length ${page.data.length} >>\nstream\n');
      write(page.data);
      writeText('\nendstream\nendobj\n');
    }

    final xrefOffset = length;
    final count = offsets.length + 1;
    writeText('xref\n0 $count\n');
    writeText('0000000000 65535 f \n');
    for (final offset in offsets) {
      writeText('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    writeText('trailer\n<< /Size $count /Root 1 0 R >>\nstartxref\n$xrefOffset\n%%EOF\n');
    return out.takeBytes();
  }
}
