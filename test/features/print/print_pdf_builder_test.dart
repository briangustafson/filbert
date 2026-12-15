// The print PDF (m5-design §5.1, §7): pages, their size, and the picture
// embedded once. The pages' look is checked by the sheet painter's goldens
// and by eye in T4.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dartcv4/dartcv.dart' as cv;
import 'package:filbert/core/units/length_unit.dart';
import 'package:filbert/features/print/data/print_pdf_builder.dart';
import 'package:filbert/features/print/domain/print_layout.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:filbert/features/print/domain/print_sheets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

Uint8List _jpeg() {
  final bgr = cv.Mat.zeros(200, 160, cv.MatType.CV_8UC3);
  final (ok, bytes) = cv.imencode('.jpg', bgr);
  bgr.dispose();
  expect(ok, isTrue);
  return bytes;
}

void main() {
  final letter = PrintSettings.defaults(LengthUnit.inches)
      .copyWith(orientation: PrintOrientation.portrait);

  Future<String> build({required bool overview}) async {
    final layout = PrintLayout.of(
      pictureWidth: 16,
      pictureHeight: 20,
      settings: letter,
    );
    final sheets = PrintSheets.of(
      layout,
      unit: LengthUnit.inches,
      overview: overview,
      projectName: 'Still life',
      paperLabel: 'Letter',
    );
    final pdf = await buildPrintPdf(
      sheets: sheets.sheets,
      jpeg: _jpeg(),
      pictureWidth: 16,
      pictureHeight: 20,
      title: 'Still life',
      compress: false,
    );
    expect(utf8.decode(pdf.sublist(0, 5)), '%PDF-');
    return latin1.decode(pdf);
  }

  int count(String pdf, String pattern) =>
      RegExp(pattern).allMatches(pdf).length;

  test('one page per sheet, Letter size, the picture embedded once', () async {
    final pdf = await build(overview: true);
    expect(count(pdf, r'/Type\s*/Page\b(?!s)'), 10);
    expect(count(pdf, r'/MediaBox\s*\[\s*0\s+0\s+612\s+792\s*\]'), 10);
    expect(count(pdf, r'/Subtype\s*/Image'), 1);
    // Every page draws it.
    expect(count(pdf, r'/I\d+\s+Do'), 10);
  });

  test('without the overview, one page fewer', () async {
    final pdf = await build(overview: false);
    expect(count(pdf, r'/Type\s*/Page\b(?!s)'), 9);
  });

  test('every line of text fits inside the sheet in Helvetica', () {
    final doc = PdfDocument();
    final regular = PdfFont.helvetica(doc);
    final bold = PdfFont.helveticaBold(doc);
    for (final unit in LengthUnit.values) {
      final settings = PrintSettings.defaults(unit);
      final layout = PrintLayout.of(
        pictureWidth: 30,
        pictureHeight: 40,
        settings: settings,
        edges: const PrintEdges.all(0.5),
      );
      final sheets = PrintSheets.of(
        layout,
        unit: unit,
        overview: true,
        projectName: 'A fairly long project name, 2026',
        paperLabel: settings.paper.label,
      ).sheets;
      for (final sheet in sheets) {
        for (final t in sheet.items.whereType<TextItem>()) {
          final font = t.bold ? bold : regular;
          final width = font.stringMetrics(t.text).advanceWidth * t.size / 72;
          final (start, end) = switch (t.align) {
            SheetTextAlign.start => (t.x, t.x + width),
            SheetTextAlign.center => (t.x - width / 2, t.x + width / 2),
            SheetTextAlign.end => (t.x - width, t.x),
          };
          final across = t.rotated ? sheet.height : sheet.width;
          final along = t.rotated ? t.y : null;
          if (along == null) {
            expect(start, greaterThanOrEqualTo(0), reason: t.text);
            expect(end, lessThanOrEqualTo(across), reason: t.text);
          } else {
            expect(along - width / 2, greaterThanOrEqualTo(0), reason: t.text);
            expect(
              along + width / 2,
              lessThanOrEqualTo(across),
              reason: t.text,
            );
          }
        }
      }
    }
  });
}
