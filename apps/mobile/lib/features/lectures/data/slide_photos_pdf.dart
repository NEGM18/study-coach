import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Photos of slides become one PDF, one photo per page, before upload.
///
/// The server already reads PDFs on both paths: the worker runs OCR on pages
/// that have no text (`ml_core/topics/extract.py`, Tesseract ara+eng) and the
/// Gemini fallback reads the page images. So a stack of photos needs no new
/// endpoint, and each photo keeps its place as "Slide n" in the lecture.

/// The most photos one lecture takes; more is a sign of a whole term at once.
const int maxSlidePhotos = 60;

/// Longest side, in pixels, that a non-JPEG photo is scaled down to. JPEG
/// photos go in as they are, already compressed.
const int maxPhotoSide = 1600;

/// One page image, in a form a PDF can hold.
class PdfImage {
  const new({
    required this.width,
    required this.height,
    required this.data,
    required this.isJpeg,
    this.isGray = false,
  });

  /// Raw RGBA pixels (as `dart:ui` gives them), stored as compressed RGB.
  factory fromRgba(int width, int height, Uint8List rgba) {
    final rgb = Uint8List(width * height * 3);
    for (var i = 0, j = 0; i + 3 < rgba.length && j + 2 < rgb.length;) {
      rgb[j++] = rgba[i++];
      rgb[j++] = rgba[i++];
      rgb[j++] = rgba[i++];
      i++;
    }
    return PdfImage(
      width: width,
      height: height,
      data: Uint8List.fromList(ZLibEncoder().convert(rgb)),
      isJpeg: false,
    );
  }

  /// A JPEG file, embedded unchanged (PDF `DCTDecode`). Null if [bytes] is
  /// not a baseline or progressive JPEG with a readable size.
  static PdfImage? fromJpeg(Uint8List bytes) {
    final size = jpegSize(bytes);
    // CMYK JPEGs (4 components) are decoded and re-encoded instead.
    if (size == null || (size.$3 != 1 && size.$3 != 3)) return null;
    return PdfImage(
      width: size.$1,
      height: size.$2,
      data: bytes,
      isJpeg: true,
      isGray: size.$3 == 1,
    );
  }

  final int width;
  final int height;

  /// JPEG bytes, or zlib-compressed RGB rows.
  final Uint8List data;
  final bool isJpeg;

  /// A one-channel (grayscale) JPEG.
  final bool isGray;
}

/// Width, height and colour components of a JPEG, from its first SOF marker.
(int, int, int)? jpegSize(Uint8List bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
  var i = 2;
  while (i + 9 < bytes.length) {
    if (bytes[i] != 0xFF) return null;
    final marker = bytes[i + 1];
    if (marker == 0xFF) {
      i++;
      continue;
    }
    final length = (bytes[i + 2] << 8) | bytes[i + 3];
    final isSof =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isSof) {
      final height = (bytes[i + 5] << 8) | bytes[i + 6];
      final width = (bytes[i + 7] << 8) | bytes[i + 8];
      if (width == 0 || height == 0) return null;
      return (width, height, bytes[i + 9]);
    }
    i += 2 + length;
  }
  return null;
}

/// A PDF with one page per image, in order. Each page is the image's shape,
/// with its longer side at A4's long side (842 pt).
Uint8List buildImagePdf(List<PdfImage> images) {
  if (images.isEmpty) {
    throw ArgumentError.value(images, 'images', 'needs at least one image');
  }
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  void write(String text) => out.add(latin1.encode(text));
  void startObject(int id) {
    offsets.add(out.length);
    write('$id 0 obj\n');
  }

  final pageCount = images.length;
  // Objects: 1 catalog, 2 page tree, then per page: page, image, content.
  int pageId(int index) => 3 + index * 3;
  write('%PDF-1.4\n%\u00E2\u00E3\u00CF\u00D3\n');
  startObject(1);
  write('<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
  startObject(2);
  final kids = [for (var p = 0; p < pageCount; p++) '${pageId(p)} 0 R'];
  write('<< /Type /Pages /Kids [${kids.join(' ')}] /Count $pageCount >>\n');
  write('endobj\n');
  for (final (index, image) in images.indexed) {
    final id = pageId(index);
    final scale =
        842 / (image.width > image.height ? image.width : image.height);
    final w = (image.width * scale).toStringAsFixed(2);
    final h = (image.height * scale).toStringAsFixed(2);
    startObject(id);
    write(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] '
      '/Resources << /XObject << /Im$index ${id + 1} 0 R >> >> '
      '/Contents ${id + 2} 0 R >>\nendobj\n',
    );
    startObject(id + 1);
    final filter = image.isJpeg ? '/DCTDecode' : '/FlateDecode';
    write(
      '<< /Type /XObject /Subtype /Image /Width ${image.width} '
      '/Height ${image.height} /ColorSpace ${image.isGray ? '/DeviceGray' : '/DeviceRGB'} /BitsPerComponent 8 '
      '/Filter $filter /Length ${image.data.length} >>\nstream\n',
    );
    out.add(image.data);
    write('\nendstream\nendobj\n');
    final content = 'q $w 0 0 $h 0 0 cm /Im$index Do Q';
    startObject(id + 2);
    write('<< /Length ${content.length} >>\nstream\n$content\nendstream\n');
    write('endobj\n');
  }
  final xref = out.length;
  final total = offsets.length + 1;
  write('xref\n0 $total\n0000000000 65535 f \n');
  for (final offset in offsets) {
    write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  write('trailer\n<< /Size $total /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}

/// Turns one picked photo into a page image: JPEG as it is, anything the
/// phone can decode (PNG, WebP, HEIC) scaled down and re-encoded. Null when
/// the file is not a picture the phone can read.
Future<PdfImage?> slidePhotoImage(Uint8List bytes) async {
  final jpeg = PdfImage.fromJpeg(bytes);
  if (jpeg != null) return jpeg;
  try {
    final probe = await ui.instantiateImageCodec(bytes);
    final first = (await probe.getNextFrame()).image;
    final (width, height) = (first.width, first.height);
    first.dispose();
    probe.dispose();
    final longest = width > height ? width : height;
    final codec = longest > maxPhotoSide
        ? await ui.instantiateImageCodec(
            bytes,
            targetWidth: width >= height ? maxPhotoSide : null,
            targetHeight: height > width ? maxPhotoSide : null,
          )
        : await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData();
    final result = rgba == null
        ? null
        : PdfImage.fromRgba(
            image.width,
            image.height,
            rgba.buffer.asUint8List(),
          );
    image.dispose();
    codec.dispose();
    return result;
  } on Exception {
    return null;
  }
}
