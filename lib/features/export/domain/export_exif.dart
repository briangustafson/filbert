import 'dart:typed_data';

import 'package:exif/exif.dart';

import '../../../core/imaging/exif_writer.dart';
import '../../../core/imaging/image_metadata.dart';

/// The EXIF of an export (m2-design §3.5), so it shows in a photo app as
/// if the camera took it: when the original was taken, the camera, lens
/// and exposure, copied from [source] (the original's tags, as `exif`
/// reads them); upright, since the pixels are already turned; the export's
/// [width] × [height]; Software "Filbert".
///
/// Without a capture time in [source] the export is dated [now]. Location
/// (GPS), the original's thumbnail and maker notes are left out.
Uint8List exportExifApp1(
  Map<String, IfdTag> source, {
  required int width,
  required int height,
  required DateTime now,
}) {
  String? text(String key) {
    final value = source[key]?.printable.trim();
    return value == null || value.isEmpty ? null : value;
  }

  Ratio? ratio(String key) {
    final values = source[key]?.values;
    if (values is! IfdRatios || values.ratios.isEmpty) return null;
    final r = values.ratios.first;
    return r.numerator < 0 || r.denominator <= 0 ? null : r;
  }

  int? integer(String key) {
    final values = source[key]?.values;
    if (values is! IfdInts || values.ints.isEmpty) return null;
    final v = values.ints.first;
    return v < 0 || v > 0xFFFF ? null : v;
  }

  final local = now.toLocal();
  final nowText = exifDateTime(local);
  final nowOffset = exifOffset(local.timeZoneOffset);

  // The original's capture time, as written, if it reads as one.
  final original = text('EXIF DateTimeOriginal');
  final originalOffset = text('EXIF OffsetTimeOriginal');
  final taken = parseExifDateTime(original) != null
      ? (original!.substring(0, 19), _validOffset(originalOffset))
      : (nowText, nowOffset);

  final make = text('Image Make');
  final model = text('Image Model');
  final lensMake = text('EXIF LensMake');
  final lensModel = text('EXIF LensModel');
  final exposure = ratio('EXIF ExposureTime');
  final fNumber = ratio('EXIF FNumber');
  final focal = ratio('EXIF FocalLength');
  final iso = integer('EXIF ISOSpeedRatings');
  final focal35 = integer('EXIF FocalLengthIn35mmFilm');

  return exifApp1(
    ifd0: [
      if (make != null) ExifField.ascii(0x010F, make),
      if (model != null) ExifField.ascii(0x0110, model),
      ExifField.short(0x0112, 1), // Orientation: as stored
      ExifField.ascii(0x0131, 'Filbert'), // Software
      ExifField.ascii(0x0132, nowText), // DateTime: when made
    ],
    exif: [
      if (exposure != null)
        ExifField.rational(0x829A, exposure.numerator, exposure.denominator),
      if (fNumber != null)
        ExifField.rational(0x829D, fNumber.numerator, fNumber.denominator),
      if (iso != null) ExifField.short(0x8827, iso),
      ExifField.undefined(0x9000, '0232'.codeUnits), // ExifVersion
      ExifField.ascii(0x9003, taken.$1), // DateTimeOriginal
      ExifField.ascii(0x9004, taken.$1), // DateTimeDigitized
      ExifField.ascii(0x9010, nowOffset), // OffsetTime (of DateTime)
      if (taken.$2 != null) ...[
        ExifField.ascii(0x9011, taken.$2!), // OffsetTimeOriginal
        ExifField.ascii(0x9012, taken.$2!), // OffsetTimeDigitized
      ],
      if (focal != null)
        ExifField.rational(0x920A, focal.numerator, focal.denominator),
      ExifField.short(0xA001, 1), // ColorSpace: sRGB
      ExifField.long(0xA002, width), // PixelXDimension
      ExifField.long(0xA003, height), // PixelYDimension
      if (focal35 != null) ExifField.short(0xA405, focal35),
      if (lensMake != null) ExifField.ascii(0xA433, lensMake),
      if (lensModel != null) ExifField.ascii(0xA434, lensModel),
    ],
  );
}

/// "YYYY:MM:DD HH:MM:SS", EXIF's date format, of [t] as given.
String exifDateTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year.toString().padLeft(4, '0')}:${two(t.month)}:'
      '${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

/// "+HH:MM", EXIF's time zone format.
String exifOffset(Duration offset) {
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  String two(int n) => n.toString().padLeft(2, '0');
  return '$sign${two(minutes ~/ 60)}:${two(minutes % 60)}';
}

String? _validOffset(String? offset) =>
    offset != null && RegExp(r'^[+-]\d{2}:\d{2}$').hasMatch(offset)
    ? offset
    : null;
