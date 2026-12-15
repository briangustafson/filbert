import 'dart:math' as math;

import '../../../core/units/length_unit.dart';
import 'print_layout.dart';
import 'print_settings.dart';

/// What goes on each printed sheet (m5-design §4), as simple drawing
/// instructions in inches from the sheet's top-left corner. One description
/// is drawn both into the PDF and on screen, so the preview is the print.

/// A drawing instruction on a sheet.
sealed class SheetItem {
  const SheetItem();
}

/// Part of the picture: [source] (in the whole picture's inches, as
/// [PrintLayout] gives them) drawn into [dest] (the same size on a tile,
/// scaled down on the overview).
class PictureItem extends SheetItem {
  const PictureItem({required this.source, required this.dest});

  final InchRect source;
  final InchRect dest;
}

/// A straight line, [width] points wide.
class LineItem extends SheetItem {
  const LineItem(
    this.x1,
    this.y1,
    this.x2,
    this.y2, {
    this.width = 0.5,
    this.color = SheetColors.ink,
  });

  final double x1, y1, x2, y2;
  final double width;
  final int color;
}

/// A rectangle, filled with [fill] and/or outlined in [stroke].
class RectItem extends SheetItem {
  const RectItem(this.rect, {this.fill, this.stroke, this.strokeWidth = 0.5});

  final InchRect rect;
  final int? fill;
  final int? stroke;
  final double strokeWidth;
}

/// A filled triangle (an arrow head).
class TriangleItem extends SheetItem {
  const TriangleItem(this.points, {this.color = SheetColors.ink});

  /// Three (x, y) corners.
  final List<(double, double)> points;
  final int color;
}

enum SheetTextAlign { start, center, end }

/// One line of text in Helvetica. [x], [y] is where it's anchored: its
/// vertical middle, and its start, centre or end by [align]. With [rotated],
/// it reads upwards (turned a quarter anticlockwise) about that point.
class TextItem extends SheetItem {
  const TextItem(
    this.text,
    this.x,
    this.y, {
    this.size = 8,
    this.bold = false,
    this.align = SheetTextAlign.start,
    this.rotated = false,
    this.color = SheetColors.ink,
  });

  final String text;
  final double x, y;

  /// In points.
  final double size;
  final bool bold;
  final SheetTextAlign align;
  final bool rotated;
  final int color;
}

/// Colors as 0xAARRGGBB.
abstract final class SheetColors {
  static const ink = 0xFF000000;
  static const muted = 0xFF666666;
  static const pageOutline = 0xFFD32F2F;
  static const labelBack = 0xFFFFFFFF;
}

/// One sheet of paper and what's on it.
class Sheet {
  const Sheet({
    required this.width,
    required this.height,
    required this.items,
    this.isOverview = false,
    this.label,
  });

  /// The paper as printed, in inches.
  final double width;
  final double height;
  final List<SheetItem> items;
  final bool isOverview;

  /// "B3"; null on the overview.
  final String? label;
}

/// The sheets of a print: the overview page (when asked for and the print
/// takes several pages), then the tiles row by row (m5-design §4).
class PrintSheets {
  PrintSheets._(this.sheets, {required this.rulerOnTiles});

  final List<Sheet> sheets;

  /// Whether the tiles have room for the ruler (a margin of at least
  /// [minRulerMargin]); without it, it's on the overview only, if printed
  /// (§4.4).
  final bool rulerOnTiles;

  /// The bottom margin the ruler needs: 0.39 in, so 10 mm qualifies.
  static const minRulerMargin = 0.39;

  /// The ruler's length: 2 in, or 5 cm.
  static double rulerLength(LengthUnit unit) =>
      unit == LengthUnit.inches ? 2 : 5 / 2.54;

  factory PrintSheets.of(
    PrintLayout layout, {
    required LengthUnit unit,
    required bool overview,
    required String projectName,
    required String paperLabel,
  }) {
    final total = layout.sheetCount(overview: overview);
    final rulerOnTiles = layout.margin >= minRulerMargin;
    final sheets = <Sheet>[
      if (overview && layout.isTiled)
        _overview(layout, unit, projectName, paperLabel, total),
      for (final (i, page) in layout.pages.indexed)
        _tile(
          layout,
          page,
          unit: unit,
          number: i + 1 + (total - layout.tileCount),
          total: total,
          projectName: projectName,
          ruler: rulerOnTiles,
        ),
    ];
    return PrintSheets._(sheets, rulerOnTiles: rulerOnTiles);
  }

  // --- Tiles ---

  static Sheet _tile(
    PrintLayout l,
    PrintPage page, {
    required LengthUnit unit,
    required int number,
    required int total,
    required String projectName,
    required bool ruler,
  }) {
    final m = l.margin;
    final part = page.part;
    final right = m + part.width;
    final bottom = m + part.height;
    final items = <SheetItem>[
      PictureItem(
        source: part,
        dest: (left: m, top: m, width: part.width, height: part.height),
      ),
      ..._header(l, page.label, 'Page $number of $total', projectName),
    ];

    // Alignment ticks where a neighbour's picture begins (§4.3).
    final tick = math.min(0.2, m * 0.6);
    final hasRight = page.col < l.cols - 1;
    final hasBelow = page.row < l.rows - 1;
    if (hasRight) {
      final x = m + l.stepX;
      items
        ..add(LineItem(x, m - tick, x, m))
        ..add(LineItem(x, bottom, x, bottom + tick));
    }
    if (hasBelow) {
      final y = m + l.stepY;
      items
        ..add(LineItem(m - tick, y, m, y))
        ..add(LineItem(right, y, right + tick, y));
    }

    // Neighbour arrows (§4.3).
    String at(int r, int c) => PrintPage(row: r, col: c, part: part).label;
    final arrow = math.min(0.08, m * 0.3);
    final midY = m + part.height / 2;
    final midX = m + part.width / 2;
    if (page.col > 0) {
      final x = m * 0.3;
      items
        ..add(_arrow(x, midY, -1, 0, arrow))
        ..add(
          TextItem(
            at(page.row, page.col - 1),
            m * 0.55,
            midY,
            size: 7,
            align: SheetTextAlign.center,
            rotated: true,
          ),
        );
    }
    if (hasRight) {
      final x = l.paperWidth - m * 0.3;
      items
        ..add(_arrow(x, midY, 1, 0, arrow))
        ..add(
          TextItem(
            at(page.row, page.col + 1),
            l.paperWidth - m * 0.55,
            midY,
            size: 7,
            align: SheetTextAlign.center,
            rotated: true,
          ),
        );
    }
    if (page.row > 0) {
      items
        ..add(_arrow(midX, m * 0.3, 0, -1, arrow))
        ..add(
          TextItem(at(page.row - 1, page.col), midX + 0.12, m * 0.3, size: 7),
        );
    }
    if (hasBelow) {
      final y = l.paperHeight - m * 0.3;
      final x = m + part.width - 0.35;
      items
        ..add(_arrow(x, y, 0, 1, arrow))
        ..add(TextItem(at(page.row + 1, page.col), x + 0.12, y, size: 7));
    }

    if (ruler) {
      items.addAll(_ruler(m, l.paperHeight - m + 0.08, unit));
    }
    return Sheet(
      width: l.paperWidth,
      height: l.paperHeight,
      items: items,
      label: page.label,
    );
  }

  /// The top margin: the label on the left; the project's name and the
  /// page number on the right (§4.2).
  static List<SheetItem> _header(
    PrintLayout l,
    String label,
    String pageText,
    String projectName,
  ) {
    final y = l.margin / 2;
    final size = math.min(9.0, l.margin * 72 * 0.5);
    return [
      TextItem(label, l.margin, y, size: size, bold: true),
      TextItem(
        projectName.isEmpty ? pageText : '$projectName · $pageText',
        l.paperWidth - l.margin,
        y,
        size: size,
        align: SheetTextAlign.end,
        color: SheetColors.muted,
      ),
    ];
  }

  /// A small triangle at ([x], [y]) pointing along ([dx], [dy]).
  static TriangleItem _arrow(
    double x,
    double y,
    double dx,
    double dy,
    double s,
  ) {
    // Tip at (x + dx·s, y + dy·s); base across the direction.
    final tip = (x + dx * s, y + dy * s);
    final b1 = (x - dx * s - dy * s, y - dy * s - dx * s);
    final b2 = (x - dx * s + dy * s, y - dy * s + dx * s);
    return TriangleItem([tip, b1, b2]);
  }

  /// The scale-check ruler (§4.4), its top-left at ([x], [y]).
  static List<SheetItem> _ruler(double x, double y, LengthUnit unit) {
    final length = rulerLength(unit);
    final items = <SheetItem>[LineItem(x, y, x + length, y, width: 0.6)];
    if (unit == LengthUnit.inches) {
      for (var i = 0; i <= 16; i++) {
        final h = i % 8 == 0
            ? 0.12
            : i % 4 == 0
            ? 0.09
            : i % 2 == 0
            ? 0.06
            : 0.04;
        final tx = x + i / 8;
        items.add(LineItem(tx, y, tx, y + h, width: 0.4));
      }
    } else {
      for (var i = 0; i <= 50; i++) {
        final h = i % 10 == 0
            ? 0.12
            : i % 5 == 0
            ? 0.09
            : 0.05;
        final tx = x + i / 25.4;
        items.add(LineItem(tx, y, tx, y + h, width: 0.3));
      }
    }
    final measure = unit == LengthUnit.inches ? '2 in' : '5 cm';
    items.add(
      TextItem(
        'This bar should measure $measure. If not, print at 100%.',
        x + length + 0.1,
        y + 0.06,
        size: 6.5,
        color: SheetColors.muted,
      ),
    );
    return items;
  }

  // --- Overview ---

  static Sheet _overview(
    PrintLayout l,
    LengthUnit unit,
    String projectName,
    String paperLabel,
    int total,
  ) {
    final m = l.margin;
    final items = <SheetItem>[
      ..._header(l, 'Overview', 'Page 1 of $total', projectName),
    ];
    var y = m + 0.15;
    final orientation = l.landscape ? 'landscape' : 'portrait';
    final printed =
        '${formatLength(l.printedWidth, unit)} × '
        '${formatLength(l.printedHeight, unit)} ${unit.code}';
    final lines = [
      'Prints $printed on $paperLabel, $orientation: '
          '${l.tileCount} pages, ${l.rows} × ${l.cols} '
          '(rows × columns).',
      if (!l.edges.isNone)
        l.edges.isEven
            ? '${formatLength(l.edges.top, unit)} ${unit.code} of the picture '
                  'is left out on each side.'
            : 'Left out of the picture: ${describeEdges(l.edges, unit)}.',
      'To assemble: trim the left and top margins of each page that has a '
          'neighbour there,',
      'lay it over that neighbour so the picture edge meets the ticks, and '
          'tape.',
    ];
    for (final line in lines) {
      items.add(TextItem(line, m, y, size: 8));
      y += 0.18;
    }

    // The picture with the pages over it, in what's left of the sheet.
    final top = y + 0.1;
    final bottomSpace = 0.45; // the ruler
    final availW = l.printableWidth;
    final availH = l.paperHeight - m - bottomSpace - top;
    final scale = math.min(availW / l.printedWidth, availH / l.printedHeight);
    final w = l.printedWidth * scale;
    final h = l.printedHeight * scale;
    final ox = m + (availW - w) / 2;
    final oy = top;
    // The printed part of the picture, scaled down.
    items.add(
      PictureItem(
        source: (
          left: l.edges.left,
          top: l.edges.top,
          width: l.printedWidth,
          height: l.printedHeight,
        ),
        dest: (left: ox, top: oy, width: w, height: h),
      ),
    );
    for (final page in l.pages) {
      final r = (
        left: ox + (page.part.left - l.edges.left) * scale,
        top: oy + (page.part.top - l.edges.top) * scale,
        width: page.part.width * scale,
        height: page.part.height * scale,
      );
      items.add(RectItem(r, stroke: SheetColors.pageOutline, strokeWidth: 0.8));
      final cx = r.left + r.width / 2;
      final cy = r.top + r.height / 2;
      items
        ..add(
          RectItem((
            left: cx - 0.15,
            top: cy - 0.09,
            width: 0.3,
            height: 0.18,
          ), fill: SheetColors.labelBack),
        )
        ..add(
          TextItem(
            page.label,
            cx,
            cy,
            size: 8,
            bold: true,
            align: SheetTextAlign.center,
          ),
        );
    }
    items.addAll(_ruler(m, l.paperHeight - m - 0.3, unit));
    return Sheet(
      width: l.paperWidth,
      height: l.paperHeight,
      items: items,
      isOverview: true,
    );
  }

  /// 16 → "16", 7.5 → "7.5", 7.625 → "7.63"; centimetres from inches.
  /// The sides with something left out, e.g. "top 0.5 in, left 0.25 in";
  /// "0.25 in on each side" when they're all the same.
  static String describeEdges(PrintEdges e, LengthUnit unit) {
    String f(double v) => '${formatLength(v, unit)} ${unit.code}';
    if (e.isEven) return '${f(e.top)} on each side';
    return [
      if (e.top > 0) 'top ${f(e.top)}',
      if (e.bottom > 0) 'bottom ${f(e.bottom)}',
      if (e.left > 0) 'left ${f(e.left)}',
      if (e.right > 0) 'right ${f(e.right)}',
    ].join(', ');
  }

  static String formatLength(double inches, LengthUnit unit) {
    final v = PrintSettings.fromInches(inches, unit);
    final s = v.toStringAsFixed(2);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}
