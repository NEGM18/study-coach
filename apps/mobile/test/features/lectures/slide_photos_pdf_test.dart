import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/lectures/data/slide_photos_pdf.dart';

/// The smallest JPEG header the size reader needs: SOI, an APP0 segment,
/// then a baseline SOF0 for a 640×480 picture with [components] channels.
Uint8List _jpegHeader({int components = 3}) => Uint8List.fromList(<int>[
  0xFF, 0xD8, // SOI
  0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, // APP0, 2 bytes of payload
  0xFF, 0xC0, 0x00, 0x11, 0x08, // SOF0, length 17, 8-bit
  0x01, 0xE0, // height 480
  0x02, 0x80, // width 640
  components,
  ...List<int>.filled(12, 0),
]);

/// A 2×1 PNG: one red pixel, one blue.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAADUlEQVR4nGP4zwAE/wEHAAH/'
  '4iOeWQAAAABJRU5ErkJggg==',
);

int _count(String text, String pattern) => pattern.allMatches(text).length;

void main() {
  test('reads a JPEG size and its colour channels', () {
    expect(jpegSize(_jpegHeader()), (640, 480, 3));
    expect(jpegSize(Uint8List.fromList(<int>[1, 2, 3, 4])), isNull);
  });

  test('a CMYK JPEG is left for the phone to decode', () {
    expect(PdfImage.fromJpeg(_jpegHeader(components: 4)), isNull);
    expect(PdfImage.fromJpeg(_jpegHeader(components: 1))!.isGray, isTrue);
  });

  test('builds one page per photo, in order, with a valid xref', () {
    final jpeg = PdfImage.fromJpeg(_jpegHeader())!;
    final rgb = PdfImage.fromRgba(
      2,
      1,
      Uint8List.fromList(<int>[255, 0, 0, 255, 0, 0, 255, 255]),
    );
    final pdf = buildImagePdf(<PdfImage>[jpeg, rgb, jpeg]);
    final text = latin1.decode(pdf);

    expect(text, startsWith('%PDF-1.4'));
    expect(text.trimRight(), endsWith('%%EOF'));
    expect(text, contains('/Count 3'));
    expect(_count(text, '/Type /Page '), 3);
    expect(_count(text, '/Filter /DCTDecode'), 2);
    expect(_count(text, '/Filter /FlateDecode'), 1);
    // A 640×480 photo fills a landscape page 842 pt wide.
    expect(text, contains('/MediaBox [0 0 842.00 631.50]'));

    // Every xref entry points at the start of its object.
    final xrefAt = int.parse(
      RegExp(r'startxref\n(\d+)').firstMatch(text)!.group(1)!,
    );
    final offsets = RegExp(r'(\d{10}) 00000 n')
        .allMatches(text.substring(xrefAt))
        .map((m) => int.parse(m.group(1)!));
    for (final (index, offset) in offsets.indexed) {
      expect(text.substring(offset), startsWith('${index + 1} 0 obj'));
    }

    final out = Platform.environment['SLIDE_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(pdf);
  });

  test('an empty list of photos is refused', () {
    expect(() => buildImagePdf(const <PdfImage>[]), throwsArgumentError);
  });

  testWidgets('a PNG photo is decoded into RGB pixels', (tester) async {
    final image = await tester.runAsync(() => slidePhotoImage(_png));
    expect(image, isNotNull);
    expect(image!.isJpeg, isFalse);
    expect((image.width, image.height), (2, 1));
    expect(ZLibDecoder().convert(image.data), <int>[255, 0, 0, 0, 0, 255]);
  });

  testWidgets('a file that is not a picture gives nothing', (tester) async {
    final image = await tester.runAsync(
      () => slidePhotoImage(Uint8List.fromList(utf8.encode('not a photo'))),
    );
    expect(image, isNull);
  });
}
