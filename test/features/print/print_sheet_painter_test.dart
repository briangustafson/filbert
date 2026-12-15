// Golden tests of printed sheets, drawn by the painter the preview uses from
// the same description as the PDF (m5-design §7). Compared with the M1 render
// tolerance (max channel difference 8, mean < 0.5), as antialiasing can
// differ slightly between hosts.
//
// Without their text: hosts draw letters differently, even in the test
// font (the Mac's goldens failed on CI's Linux by up to 255 levels at
// letter edges). What the text says and that it fits are tested in
// print_sheets_test.dart and print_pdf_builder_test.dart.
//
// Update with: flutter test --update-goldens test/features/print/print_sheet_painter_test.dart

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:filbert/core/units/length_unit.dart';
import 'package:filbert/features/print/domain/print_layout.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:filbert/features/print/domain/print_sheets.dart';
import 'package:filbert/features/print/ui/print_sheet_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pixels per inch in the goldens.
const _ppi = 40;

/// A 4:5 picture: four colored quarters and a ring, so each page's part
/// is recognisable.
Future<ui.Image> _picture() async {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  const w = 160.0, h = 200.0;
  final colors = [
    const Color(0xFFE57373),
    const Color(0xFF64B5F6),
    const Color(0xFF81C784),
    const Color(0xFFFFD54F),
  ];
  for (var i = 0; i < 4; i++) {
    c.drawRect(
      Rect.fromLTWH((i % 2) * w / 2, (i ~/ 2) * h / 2, w / 2, h / 2),
      Paint()..color = colors[i],
    );
  }
  c.drawCircle(
    const Offset(w / 2, h / 2),
    60,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = const Color(0xFF263238),
  );
  return recorder.endRecording().toImage(w.toInt(), h.toInt());
}

Future<(Uint8List, int, int)> _paint(
  Sheet sheet,
  PrintLayout layout,
  ui.Image picture,
) async {
  final w = (sheet.width * _ppi).round(), h = (sheet.height * _ppi).round();
  final recorder = ui.PictureRecorder();
  PrintSheetPainter(
    sheet: Sheet(
      width: sheet.width,
      height: sheet.height,
      items: [
        for (final item in sheet.items)
          if (item is! TextItem) item,
      ],
      isOverview: sheet.isOverview,
      label: sheet.label,
    ),
    picture: picture,
    pictureWidth: layout.pictureWidth,
    pictureHeight: layout.pictureHeight,
  ).paint(Canvas(recorder), Size(w.toDouble(), h.toDouble()));
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return (data!.buffer.asUint8List(), w, h);
}

Future<Uint8List> _png(Uint8List rgba, int w, int h) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final image =
      (await (await descriptor.instantiateCodec()).getNextFrame()).image;
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

Future<Uint8List> _decode(Uint8List png) async {
  final image = (await (await ui.instantiateImageCodec(
    png,
  )).getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

Future<void> _expectGolden(String name, (Uint8List, int, int) actual) async {
  final (rgba, w, h) = actual;
  final file = File('test/goldens/print/$name.png');
  if (autoUpdateGoldenFiles) {
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(await _png(rgba, w, h));
    return;
  }
  expect(file.existsSync(), isTrue, reason: 'missing golden ${file.path}');
  final golden = await _decode(file.readAsBytesSync());
  expect(golden.length, rgba.length);
  var maxDiff = 0;
  var sum = 0;
  for (var i = 0; i < rgba.length; i++) {
    final d = (rgba[i] - golden[i]).abs();
    maxDiff = math.max(maxDiff, d);
    sum += d;
  }
  expect(maxDiff, lessThanOrEqualTo(8), reason: '$name: max channel diff');
  expect(sum / rgba.length, lessThan(0.5), reason: '$name: mean diff');
}

void main() {
  final letter = PrintSettings.defaults(LengthUnit.inches)
      .copyWith(orientation: PrintOrientation.portrait);

  List<Sheet> sheets(PrintLayout layout) => PrintSheets.of(
    layout,
    unit: LengthUnit.inches,
    overview: true,
    projectName: 'Still life',
    paperLabel: 'Letter',
  ).sheets;

  final tiledLayout = PrintLayout.of(
    pictureWidth: 16,
    pictureHeight: 20,
    settings: letter,
  );
  final tiled = sheets(tiledLayout);

  test('overview of a 3 × 3 print', () async {
    await _expectGolden(
      'overview',
      await _paint(tiled.first, tiledLayout, await _picture()),
    );
  });

  test('a middle page (B2): ticks, arrows, ruler', () async {
    final b2 = tiled.firstWhere((s) => s.label == 'B2');
    await _expectGolden(
      'page_b2',
      await _paint(b2, tiledLayout, await _picture()),
    );
  });

  test('8 × 10 in with 0.25 in left out: one page', () async {
    final layout = PrintLayout.of(
      pictureWidth: 8,
      pictureHeight: 10,
      settings: letter,
      edges: const PrintEdges.all(0.25),
    );
    final one = sheets(layout);
    expect(one, hasLength(1));
    await _expectGolden(
      'one_page_edges',
      await _paint(one.single, layout, await _picture()),
    );
  });
}
