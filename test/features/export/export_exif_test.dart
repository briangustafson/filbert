// What an export's EXIF copies from the original (m2-design §3.5): the
// capture time, camera, lens and exposure; never location.

import 'package:exif/exif.dart';
import 'package:filbert/core/imaging/exif_writer.dart';
import 'package:filbert/features/export/domain/export_exif.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  IfdTag text(String s) => IfdTag(
    tag: 0,
    tagType: 'ASCII',
    printable: s,
    values: IfdBytes.fromList(s.codeUnits),
  );
  IfdTag ratio(int n, int d) => IfdTag(
    tag: 0,
    tagType: 'Ratio',
    printable: '$n/$d',
    values: IfdRatios([Ratio(n, d)]),
  );
  IfdTag int_(int v) =>
      IfdTag(tag: 0, tagType: 'Short', printable: '$v', values: IfdInts([v]));

  final now = DateTime.utc(2026, 12, 5, 10);

  Future<Map<String, String>> written(Map<String, IfdTag> source) async {
    final jpeg = insertExif(
      fixtureImage('no_exif.jpg').readAsBytesSync(),
      exportExifApp1(source, width: 8000, height: 6000, now: now),
    );
    return {
      for (final MapEntry(:key, :value) in (await readExifFromBytes(
        jpeg,
      )).entries)
        key: value.printable,
    };
  }

  test('camera, lens and exposure are copied; location is not', () async {
    final exif = await written({
      'Image Make': text('Google'),
      'Image Model': text('Pixel 11'),
      'Image Orientation': int_(6),
      'EXIF DateTimeOriginal': text('2026:03:05 14:00:00'),
      'EXIF OffsetTimeOriginal': text('-05:00'),
      'EXIF ExposureTime': ratio(1, 120),
      'EXIF FNumber': ratio(17, 10),
      'EXIF ISOSpeedRatings': int_(200),
      'EXIF FocalLength': ratio(69, 10),
      'EXIF FocalLengthIn35mmFilm': int_(24),
      'EXIF LensMake': text('Google'),
      'EXIF LensModel': text('Pixel 11 back camera'),
      'GPS GPSLatitude': ratio(51, 1),
      'GPS GPSLongitude': ratio(0, 1),
      'EXIF MakerNote': text('secret'),
    });
    expect(exif['Image Make'], 'Google');
    expect(exif['Image Model'], 'Pixel 11');
    expect(exif['Image Orientation'], 'Horizontal (normal)');
    expect(exif['Image Software'], 'Filbert');
    expect(exif['Image DateTime'], exifDateTime(now.toLocal()));
    expect(exif['EXIF DateTimeOriginal'], '2026:03:05 14:00:00');
    expect(exif['EXIF DateTimeDigitized'], '2026:03:05 14:00:00');
    expect(exif['EXIF OffsetTimeOriginal'], '-05:00');
    expect(exif['EXIF ExposureTime'], '1/120');
    expect(exif['EXIF FNumber'], '17/10');
    expect(exif['EXIF ISOSpeedRatings'], '200');
    expect(exif['EXIF FocalLength'], '69/10');
    expect(exif['EXIF FocalLengthIn35mmFilm'], '24');
    expect(exif['EXIF LensModel'], 'Pixel 11 back camera');
    expect(exif['EXIF ExifImageWidth'], '8000');
    expect(exif['EXIF ExifImageLength'], '6000');
    expect(exif.keys.where((k) => k.startsWith('GPS')), isEmpty);
    expect(exif['EXIF MakerNote'], isNull);
  });

  test('an unreadable capture time is replaced by the export time', () async {
    final exif = await written({
      'EXIF DateTimeOriginal': text('0000:00:00 00:00:00'),
      'EXIF OffsetTimeOriginal': text('+09:00'),
    });
    final local = now.toLocal();
    expect(exif['EXIF DateTimeOriginal'], exifDateTime(local));
    expect(exif['EXIF OffsetTimeOriginal'], exifOffset(local.timeZoneOffset));
  });

  test('a malformed time zone is left out', () async {
    final exif = await written({
      'EXIF DateTimeOriginal': text('2026:03:05 14:00:00'),
      'EXIF OffsetTimeOriginal': text('soon'),
    });
    expect(exif['EXIF DateTimeOriginal'], '2026:03:05 14:00:00');
    expect(exif['EXIF OffsetTimeOriginal'], isNull);
  });

  test('formats', () {
    expect(exifDateTime(DateTime(2026, 3, 5, 4, 7, 9)), '2026:03:05 04:07:09');
    expect(exifOffset(const Duration(hours: 5, minutes: 30)), '+05:30');
    expect(exifOffset(const Duration(hours: -3, minutes: -30)), '-03:30');
    expect(exifOffset(Duration.zero), '+00:00');
  });
}
