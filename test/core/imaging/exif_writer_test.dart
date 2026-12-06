// The EXIF writer behind exports' metadata (m2-design §3.5): what it
// writes reads back with the `exif` package, and the JPEG still decodes.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:exif/exif.dart';
import 'package:filbert/core/imaging/exif_writer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  Future<(int, int)> sizeOf(Uint8List jpeg) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(jpeg);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = (descriptor.width, descriptor.height);
    descriptor.dispose();
    buffer.dispose();
    return size;
  }

  test('fields of each type read back', () async {
    final app1 = exifApp1(
      ifd0: [
        ExifField.ascii(0x0110, 'Pixel 11'),
        ExifField.ascii(0x010F, 'Google'), // out of order: sorted on write
        ExifField.short(0x0112, 1),
      ],
      exif: [
        ExifField.rational(0x829A, 1, 120),
        ExifField.short(0x8827, 200),
        ExifField.undefined(0x9000, '0232'.codeUnits),
        ExifField.ascii(0x9003, '2026:03:05 14:00:00'),
        ExifField.long(0xA002, 7000),
      ],
    );
    final jpeg = insertExif(
      fixtureImage('no_exif.jpg').readAsBytesSync(),
      app1,
    );
    final tags = await readExifFromBytes(jpeg);
    expect(tags['Image Make']?.printable, 'Google');
    expect(tags['Image Model']?.printable, 'Pixel 11');
    expect(tags['Image Orientation']?.values.firstAsInt(), 1);
    expect(tags['EXIF ExposureTime']?.printable, '1/120');
    expect(tags['EXIF ISOSpeedRatings']?.values.firstAsInt(), 200);
    expect(tags['EXIF ExifVersion']?.printable, '0232');
    expect(tags['EXIF DateTimeOriginal']?.printable, '2026:03:05 14:00:00');
    expect(tags['EXIF ExifImageWidth']?.values.firstAsInt(), 7000);
    expect(await sizeOf(jpeg), (40, 30));
  });

  test('without Exif fields, IFD0 alone', () async {
    final app1 = exifApp1(ifd0: [ExifField.ascii(0x0131, 'Filbert')]);
    final jpeg = insertExif(
      fixtureImage('no_exif.jpg').readAsBytesSync(),
      app1,
    );
    final tags = await readExifFromBytes(jpeg);
    expect(tags['Image Software']?.printable, 'Filbert');
    expect(tags.keys.where((k) => k.startsWith('EXIF')), isEmpty);
  });

  test("replaces the JPEG's own EXIF, so the old orientation goes", () async {
    // orientation_6.jpg says "turn a quarter"; after this it doesn't.
    final source = fixtureImage('orientation_6.jpg').readAsBytesSync();
    expect(
      (await readExifFromBytes(
        source,
      ))['Image Orientation']?.values.firstAsInt(),
      6,
    );
    final jpeg = insertExif(
      source,
      exifApp1(ifd0: [ExifField.short(0x0112, 1)]),
    );
    final tags = await readExifFromBytes(jpeg);
    expect(tags['Image Orientation']?.values.firstAsInt(), 1);
    expect(tags['EXIF DateTimeOriginal'], isNull);
    expect(await sizeOf(jpeg), (40, 30), reason: 'no longer turned');
    expect(jpeg.sublist(0, 4), [0xFF, 0xD8, 0xFF, 0xE1]);
  });

  test('odd characters are dropped from text', () async {
    final app1 = exifApp1(ifd0: [ExifField.ascii(0x010F, ' Café\n')]);
    final tags = await readExifFromBytes(
      insertExif(fixtureImage('no_exif.jpg').readAsBytesSync(), app1),
    );
    expect(tags['Image Make']?.printable, 'Caf');
  });

  test('not a JPEG', () {
    expect(
      () => insertExif(Uint8List.fromList([1, 2, 3, 4]), Uint8List(0)),
      throwsArgumentError,
    );
  });
}
