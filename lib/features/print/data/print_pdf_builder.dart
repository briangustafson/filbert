import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show Matrix4;
import 'package:pdf/pdf.dart';

import '../domain/print_sheets.dart';

/// Builds the print's PDF (m5-design §5.1): [sheets] drawn on pages of their
/// paper size, with the picture ([jpeg], the whole picture of
/// [pictureWidth] × [pictureHeight] inches) embedded once and shown in part
/// on each page. Runs in an isolate.
Future<Uint8List> buildPrintPdf({
  required List<Sheet> sheets,
  required Uint8List jpeg,
  required double pictureWidth,
  required double pictureHeight,
  String? title,
  bool compress = true,
}) => Isolate.run(
  () => _build(
    sheets,
    jpeg,
    pictureWidth,
    pictureHeight,
    title: title,
    compress: compress,
  ),
);

/// Points per inch.
const _pt = 72.0;

Future<Uint8List> _build(
  List<Sheet> sheets,
  Uint8List jpeg,
  double pictureWidth,
  double pictureHeight, {
  String? title,
  required bool compress,
}) {
  final doc = PdfDocument(compress: compress);
  if (title != null) PdfInfo(doc, title: title, creator: 'Filbert');
  final image = PdfImage.jpeg(doc, image: jpeg);
  final regular = PdfFont.helvetica(doc);
  final bold = PdfFont.helveticaBold(doc);

  for (final sheet in sheets) {
    final page = PdfPage(
      doc,
      pageFormat: PdfPageFormat(sheet.width * _pt, sheet.height * _pt),
    );
    final g = page.getGraphics();
    final h = sheet.height * _pt;
    // Sheet inches (from the top-left) to PDF points (from the bottom-left).
    double x(double inches) => inches * _pt;
    double y(double inches) => h - inches * _pt;

    for (final item in sheet.items) {
      switch (item) {
        case PictureItem(:final source, :final dest):
          // The whole picture scaled so [source] lands on [dest], clipped.
          final sx = dest.width / source.width;
          final sy = dest.height / source.height;
          final left = dest.left - source.left * sx;
          final top = dest.top - source.top * sy;
          g
            ..saveContext()
            ..drawRect(
              x(dest.left),
              y(dest.top + dest.height),
              dest.width * _pt,
              dest.height * _pt,
            )
            ..clipPath()
            ..drawImage(
              image,
              x(left),
              y(top + pictureHeight * sy),
              pictureWidth * sx * _pt,
              pictureHeight * sy * _pt,
            )
            ..restoreContext();
        case LineItem(:final x1, :final y1, :final x2, :final y2):
          g
            ..setStrokeColor(PdfColor.fromInt(item.color))
            ..setLineWidth(item.width)
            ..moveTo(x(x1), y(y1))
            ..lineTo(x(x2), y(y2))
            ..strokePath();
        case RectItem(:final rect):
          final args = (
            x(rect.left),
            y(rect.top + rect.height),
            rect.width * _pt,
            rect.height * _pt,
          );
          if (item.fill case final fill?) {
            g
              ..setFillColor(PdfColor.fromInt(fill))
              ..drawRect(args.$1, args.$2, args.$3, args.$4)
              ..fillPath();
          }
          if (item.stroke case final stroke?) {
            g
              ..setStrokeColor(PdfColor.fromInt(stroke))
              ..setLineWidth(item.strokeWidth)
              ..drawRect(args.$1, args.$2, args.$3, args.$4)
              ..strokePath();
          }
        case TriangleItem(:final points):
          g
            ..setFillColor(PdfColor.fromInt(item.color))
            ..moveTo(x(points[0].$1), y(points[0].$2))
            ..lineTo(x(points[1].$1), y(points[1].$2))
            ..lineTo(x(points[2].$1), y(points[2].$2))
            ..closePath()
            ..fillPath();
        case TextItem():
          final font = item.bold ? bold : regular;
          final width = font.stringMetrics(item.text).advanceWidth * item.size;
          final dx = switch (item.align) {
            SheetTextAlign.start => 0.0,
            SheetTextAlign.center => -width / 2,
            SheetTextAlign.end => -width,
          };
          // Baseline about a third of the size below the middle.
          final dy = -item.size * 0.35;
          g
            ..saveContext()
            ..setTransform(
              Matrix4.translationValues(x(item.x), y(item.y), 0)
                ..rotateZ(item.rotated ? 1.5707963267948966 : 0),
            )
            ..setFillColor(PdfColor.fromInt(item.color))
            ..drawString(font, item.size, item.text, dx, dy)
            ..restoreContext();
      }
    }
  }
  return doc.save();
}
