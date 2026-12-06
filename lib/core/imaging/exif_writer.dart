import 'dart:convert';
import 'dart:typed_data';

/// One EXIF field to write: a TIFF tag, its type and its value bytes
/// (big-endian).
class ExifField {
  const ExifField._(this.tag, this.type, this.count, this.data);

  /// A NUL-terminated ASCII string.
  factory ExifField.ascii(int tag, String value) {
    final bytes = [...latin1.encode(_printable(value)), 0];
    return ExifField._(tag, _ascii, bytes.length, Uint8List.fromList(bytes));
  }

  factory ExifField.short(int tag, int value) => ExifField._(
    tag,
    _short,
    1,
    (ByteData(2)..setUint16(0, value)).buffer.asUint8List(),
  );

  factory ExifField.long(int tag, int value) => ExifField._(
    tag,
    _long,
    1,
    (ByteData(4)..setUint32(0, value)).buffer.asUint8List(),
  );

  factory ExifField.rational(int tag, int numerator, int denominator) =>
      ExifField._(
        tag,
        _rational,
        1,
        (ByteData(8)
              ..setUint32(0, numerator)
              ..setUint32(4, denominator))
            .buffer
            .asUint8List(),
      );

  factory ExifField.undefined(int tag, List<int> bytes) =>
      ExifField._(tag, _undefined, bytes.length, Uint8List.fromList(bytes));

  final int tag;
  final int type;
  final int count;
  final Uint8List data;

  static const _ascii = 2, _short = 3, _long = 4, _rational = 5;
  static const _undefined = 7;

  /// Drops what isn't printable ASCII, so a field can't break the format.
  static String _printable(String s) =>
      s.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
}

/// The tag in IFD0 that points to the Exif IFD.
const _exifIfdPointer = 0x8769;

/// A JPEG APP1 segment holding [ifd0] and, if any, [exif] fields (a
/// big-endian TIFF structure). Fields are written in tag order.
Uint8List exifApp1({
  required List<ExifField> ifd0,
  List<ExifField> exif = const [],
}) {
  final main = [...ifd0]..sort((a, b) => a.tag.compareTo(b.tag));
  final sub = [...exif]..sort((a, b) => a.tag.compareTo(b.tag));
  final hasSub = sub.isNotEmpty;

  int ifdSize(int entries) => 2 + 12 * entries + 4;
  int extra(List<ExifField> fields) => fields.fold(
    0,
    (sum, f) =>
        sum + (f.data.length > 4 ? f.data.length + f.data.length % 2 : 0),
  );

  final ifd0Entries = main.length + (hasSub ? 1 : 0);
  final ifd0Offset = 8;
  final ifd0DataOffset = ifd0Offset + ifdSize(ifd0Entries);
  final subOffset = ifd0DataOffset + extra(main);
  final subDataOffset = subOffset + ifdSize(sub.length);
  final tiffLength = hasSub ? subDataOffset + extra(sub) : subOffset;

  final tiff = ByteData(tiffLength);
  tiff
    ..setUint16(0, 0x4D4D) // "MM": big-endian
    ..setUint16(2, 42)
    ..setUint32(4, ifd0Offset);

  void writeIfd(
    int offset,
    int dataOffset,
    List<ExifField> fields, {
    int? subPointer,
  }) {
    final entries = [
      ...fields,
      if (subPointer != null) ExifField.long(_exifIfdPointer, subPointer),
    ]..sort((a, b) => a.tag.compareTo(b.tag));
    tiff.setUint16(offset, entries.length);
    var at = offset + 2;
    var data = dataOffset;
    for (final f in entries) {
      tiff
        ..setUint16(at, f.tag)
        ..setUint16(at + 2, f.type)
        ..setUint32(at + 4, f.count);
      if (f.data.length <= 4) {
        for (var i = 0; i < f.data.length; i++) {
          tiff.setUint8(at + 8 + i, f.data[i]);
        }
      } else {
        tiff.setUint32(at + 8, data);
        for (var i = 0; i < f.data.length; i++) {
          tiff.setUint8(data + i, f.data[i]);
        }
        data += f.data.length + f.data.length % 2; // word-aligned
      }
      at += 12;
    }
    tiff.setUint32(at, 0); // no next IFD
  }

  writeIfd(
    ifd0Offset,
    ifd0DataOffset,
    main,
    subPointer: hasSub ? subOffset : null,
  );
  if (hasSub) writeIfd(subOffset, subDataOffset, sub);

  final payload = [...ascii.encode('Exif'), 0, 0, ...tiff.buffer.asUint8List()];
  final length = payload.length + 2;
  if (length > 0xFFFF) throw ArgumentError('EXIF too large');
  return Uint8List.fromList([
    0xFF,
    0xE1,
    length >> 8,
    length & 0xFF,
    ...payload,
  ]);
}

/// [jpeg] with [app1] right after its start marker, in place of any JFIF
/// (APP0) or EXIF (APP1) segments there, as a camera writes it.
Uint8List insertExif(Uint8List jpeg, Uint8List app1) {
  if (jpeg.length < 4 || jpeg[0] != 0xFF || jpeg[1] != 0xD8) {
    throw ArgumentError('Not a JPEG');
  }
  var at = 2;
  while (at + 4 <= jpeg.length &&
      jpeg[at] == 0xFF &&
      (jpeg[at + 1] == 0xE0 || jpeg[at + 1] == 0xE1)) {
    at += 2 + (jpeg[at + 2] << 8 | jpeg[at + 3]);
  }
  return Uint8List(2 + app1.length + jpeg.length - at)
    ..setRange(0, 2, jpeg)
    ..setRange(2, 2 + app1.length, app1)
    ..setRange(2 + app1.length, 2 + app1.length + jpeg.length - at, jpeg, at);
}
