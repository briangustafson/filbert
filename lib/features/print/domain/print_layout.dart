import 'dart:math' as math;

import 'print_settings.dart';

/// A rectangle in inches.
typedef InchRect = ({double left, double top, double width, double height});

/// One sheet of a tiled print (m5-design §4): the part of the picture it
/// shows, which is drawn at the top-left of the sheet's printable area.
class PrintPage {
  const PrintPage({required this.row, required this.col, required this.part});

  /// From 0, top to bottom and left to right.
  final int row;
  final int col;

  /// The part of the picture on this sheet, in picture inches from its
  /// top-left corner.
  final InchRect part;

  /// "B3": row letter, column number (m5-design §4.2).
  String get label => '${rowLetters(row)}${col + 1}';

  /// A, B, … Z, AA, AB, … for rows 0, 1, … (spreadsheet style).
  static String rowLetters(int row) {
    var n = row + 1;
    final letters = <String>[];
    while (n > 0) {
      n--;
      letters.add(String.fromCharCode(0x41 + n % 26));
      n ~/= 26;
    }
    return letters.reversed.join();
  }
}

/// How a picture of a given size is split across sheets of paper (m5-design
/// §4.1). Pure geometry, in inches, shared by the preview and the PDF.
class PrintLayout {
  const PrintLayout._({
    required this.pictureWidth,
    required this.pictureHeight,
    required this.edge,
    required this.paperWidth,
    required this.paperHeight,
    required this.margin,
    required this.overlap,
    required this.rows,
    required this.cols,
  });

  /// The whole picture's size at this print's scale, edges included.
  final double pictureWidth;
  final double pictureHeight;

  /// Left out on each side and not printed (m5-design §3.2); 0 for none.
  final double edge;

  /// The part that's printed: the picture less [edge] on each side.
  double get printedWidth => pictureWidth - 2 * edge;
  double get printedHeight => pictureHeight - 2 * edge;

  /// At least this much of the picture is printed each way: 1 in.
  static const minPrinted = 1.0;

  /// The most [edge] can be for a [width] × [height] picture.
  static double maxEdge(double width, double height) =>
      math.max(0, (math.min(width, height) - minPrinted) / 2);

  /// The sheet as it's printed (in its orientation).
  final double paperWidth;
  final double paperHeight;

  final double margin;

  /// The overlap actually used: the setting, reduced so a step stays at
  /// least [minStep] (§4.1).
  final double overlap;

  final int rows;
  final int cols;

  /// More sheets than this make the screen ask first (§4.1).
  static const maxPages = 100;

  /// Each sheet moves on at least this far past its neighbour: 1 in.
  static const minStep = 1.0;

  bool get landscape => paperWidth > paperHeight;

  /// The printable area of a sheet: the paper less its margins.
  double get printableWidth => paperWidth - 2 * margin;
  double get printableHeight => paperHeight - 2 * margin;

  /// How far each column and row moves on along the picture.
  double get stepX => printableWidth - overlap;
  double get stepY => printableHeight - overlap;

  int get tileCount => rows * cols;
  bool get isTiled => tileCount > 1;

  /// Sheets printed: the tiles, plus the overview page when [overview] is on
  /// and the print is tiled (§2 proposal 6).
  int sheetCount({required bool overview}) =>
      tileCount + (overview && isTiled ? 1 : 0);

  bool exceedsLimit({required bool overview}) =>
      sheetCount(overview: overview) > maxPages;

  /// The tiles, row by row.
  List<PrintPage> get pages => [
    for (var r = 0; r < rows; r++)
      for (var c = 0; c < cols; c++)
        PrintPage(row: r, col: c, part: _part(r, c)),
  ];

  /// In the whole picture's coordinates, so with edges left out the first
  /// page starts at ([edge], [edge]).
  InchRect _part(int r, int c) {
    final left = c * stepX;
    final top = r * stepY;
    return (
      left: edge + left,
      top: edge + top,
      width: math.min(printableWidth, printedWidth - left),
      height: math.min(printableHeight, printedHeight - top),
    );
  }

  /// [pictureWidth] × [pictureHeight] inches on [settings]' paper, less
  /// [edge] on each side (kept within [maxEdge]). With
  /// [PrintOrientation.auto], the orientation that needs fewer sheets;
  /// portrait on a tie.
  factory PrintLayout.of({
    required double pictureWidth,
    required double pictureHeight,
    required PrintSettings settings,
    double edge = 0,
  }) {
    assert(pictureWidth > 0 && pictureHeight > 0);
    final e = edge.clamp(0.0, maxEdge(pictureWidth, pictureHeight));
    PrintLayout build(bool landscape) => _build(
      pictureWidth,
      pictureHeight,
      settings,
      landscape: landscape,
      edge: e,
    );
    return switch (settings.orientation) {
      PrintOrientation.portrait => build(false),
      PrintOrientation.landscape => build(true),
      PrintOrientation.auto => () {
        final portrait = build(false);
        final landscape = build(true);
        return landscape.tileCount < portrait.tileCount ? landscape : portrait;
      }(),
    };
  }

  static PrintLayout _build(
    double w,
    double h,
    PrintSettings settings, {
    required bool landscape,
    double edge = 0,
  }) {
    final paper = settings.paper;
    final paperW = landscape ? paper.height : paper.width;
    final paperH = landscape ? paper.width : paper.height;
    final margin = settings.marginInches;
    final printW = paperW - 2 * margin;
    final printH = paperH - 2 * margin;
    final overlap = math.max(
      0.0,
      math.min(settings.overlapInches, math.min(printW, printH) - minStep),
    );
    int count(double size, double printable) {
      if (size <= printable + _epsilon) return 1;
      return ((size - overlap - _epsilon) / (printable - overlap)).ceil();
    }

    return PrintLayout._(
      pictureWidth: w,
      pictureHeight: h,
      edge: edge,
      paperWidth: paperW,
      paperHeight: paperH,
      margin: margin,
      overlap: overlap,
      rows: count(h - 2 * edge, printH),
      cols: count(w - 2 * edge, printW),
    );
  }

  /// The largest size a picture of [aspect] (width ÷ height) prints at on one
  /// sheet, and that sheet's layout. With [PrintOrientation.auto], whichever
  /// orientation gives the larger print; portrait on a tie.
  static PrintLayout fitToPage(double aspect, PrintSettings settings) {
    assert(aspect > 0);
    PrintLayout fit(bool landscape) {
      final paper = settings.paper;
      final margin = settings.marginInches;
      final printW = (landscape ? paper.height : paper.width) - 2 * margin;
      final printH = (landscape ? paper.width : paper.height) - 2 * margin;
      final w = math.min(printW, printH * aspect);
      return _build(w, w / aspect, settings, landscape: landscape);
    }

    return switch (settings.orientation) {
      PrintOrientation.portrait => fit(false),
      PrintOrientation.landscape => fit(true),
      PrintOrientation.auto => () {
        final portrait = fit(false);
        final landscape = fit(true);
        return landscape.pictureWidth > portrait.pictureWidth + _epsilon
            ? landscape
            : portrait;
      }(),
    };
  }

  /// Rounding slack, in inches.
  static const _epsilon = 1e-6;
}
