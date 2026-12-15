import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../domain/print_sheets.dart';

/// Draws a [Sheet] the way the PDF prints it (m5-design §3.6), scaled to the
/// canvas: a white sheet, then its items. [picture] is the whole picture,
/// [pictureWidth] × [pictureHeight] inches at the print's scale; null draws
/// a gray stand-in.
class PrintSheetPainter extends CustomPainter {
  const PrintSheetPainter({
    required this.sheet,
    required this.picture,
    required this.pictureWidth,
    required this.pictureHeight,
  });

  final Sheet sheet;
  final ui.Image? picture;
  final double pictureWidth;
  final double pictureHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final k = math.min(size.width / sheet.width, size.height / sheet.height);
    // Points to canvas units: a point is 1/72 in.
    final pt = k / 72;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, sheet.width * k, sheet.height * k),
      Paint()..color = Colors.white,
    );
    Rect r((double, double, double, double) v) =>
        Rect.fromLTWH(v.$1 * k, v.$2 * k, v.$3 * k, v.$4 * k);

    for (final item in sheet.items) {
      switch (item) {
        case PictureItem(:final source, :final dest):
          final d = r((dest.left, dest.top, dest.width, dest.height));
          final image = picture;
          if (image == null) {
            canvas.drawRect(d, Paint()..color = const Color(0xFFBDBDBD));
            continue;
          }
          final px = image.width / pictureWidth;
          final py = image.height / pictureHeight;
          canvas.drawImageRect(
            image,
            Rect.fromLTWH(
              source.left * px,
              source.top * py,
              source.width * px,
              source.height * py,
            ),
            d,
            Paint()..filterQuality = FilterQuality.medium,
          );
        case LineItem(:final x1, :final y1, :final x2, :final y2):
          canvas.drawLine(
            Offset(x1 * k, y1 * k),
            Offset(x2 * k, y2 * k),
            Paint()
              ..color = Color(item.color)
              ..strokeWidth = math.max(item.width * pt, 0.5),
          );
        case RectItem(:final rect):
          final d = r((rect.left, rect.top, rect.width, rect.height));
          if (item.fill case final fill?) {
            canvas.drawRect(d, Paint()..color = Color(fill));
          }
          if (item.stroke case final stroke?) {
            canvas.drawRect(
              d,
              Paint()
                ..style = PaintingStyle.stroke
                ..color = Color(stroke)
                ..strokeWidth = math.max(item.strokeWidth * pt, 0.5),
            );
          }
        case TriangleItem(:final points):
          canvas.drawPath(
            Path()..addPolygon([
              for (final (x, y) in points) Offset(x * k, y * k),
            ], true),
            Paint()..color = Color(item.color),
          );
        case TextItem():
          final painter = TextPainter(
            text: TextSpan(
              text: item.text,
              style: TextStyle(
                color: Color(item.color),
                fontSize: item.size * pt,
                fontWeight: item.bold ? FontWeight.bold : FontWeight.normal,
                height: 1,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          final dx = switch (item.align) {
            SheetTextAlign.start => 0.0,
            SheetTextAlign.center => -painter.width / 2,
            SheetTextAlign.end => -painter.width,
          };
          canvas
            ..save()
            ..translate(item.x * k, item.y * k);
          if (item.rotated) canvas.rotate(-math.pi / 2);
          painter.paint(canvas, Offset(dx, -painter.height / 2));
          canvas.restore();
          painter.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(PrintSheetPainter old) =>
      old.sheet != sheet ||
      old.picture != picture ||
      old.pictureWidth != pictureWidth ||
      old.pictureHeight != pictureHeight;
}
