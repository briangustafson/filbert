// Tiling math (m5-design §4.1, §7).

import 'package:filbert/core/units/length_unit.dart';
import 'package:filbert/features/print/domain/paper_size.dart';
import 'package:filbert/features/print/domain/print_layout.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Letter, 0.5 in margins and overlap: 7.5 × 10 in printable, steps of
  // 7 × 9.5 in.
  final letter = PrintSettings.defaults(LengthUnit.inches);
  final portrait = letter.copyWith(orientation: PrintOrientation.portrait);

  PrintLayout layout(double w, double h, [PrintSettings? s]) =>
      PrintLayout.of(pictureWidth: w, pictureHeight: h, settings: s ?? letter);

  group('tiling', () {
    test('a picture that fits is one page, whatever the overlap', () {
      final l = layout(6, 8);
      expect((l.rows, l.cols, l.isTiled), (1, 1, false));
      expect(l.pages.single.part, (
        left: 0.0,
        top: 0.0,
        width: 6.0,
        height: 8.0,
      ));
      expect(l.sheetCount(overview: true), 1, reason: 'no overview for one');
    });

    test('an exact fit is one page', () {
      final l = layout(7.5, 10, portrait);
      expect(l.tileCount, 1);
    });

    test('just over the printable width takes a second column', () {
      final l = layout(7.6, 10, portrait);
      expect((l.rows, l.cols), (1, 2));
      final [a, b] = l.pages;
      expect(a.part.width, 7.5);
      // The second starts one step on, sharing the overlap.
      expect(b.part.left, 7.0);
      expect(b.part.width, closeTo(0.6, 1e-9));
    });

    test('16 × 20 in on Letter: 3 × 2, partial last row and column', () {
      final l = layout(16, 20, portrait);
      // Columns: (16 − 0.5) ÷ 7 → 3; rows: (20 − 0.5) ÷ 9.5 → 3.
      expect((l.rows, l.cols), (3, 3));
      final last = l.pages.last;
      expect(last.label, 'C3');
      expect(last.part.left, 14.0);
      expect(last.part.width, closeTo(2, 1e-9));
      expect(last.part.top, 19.0);
      expect(last.part.height, closeTo(1, 1e-9));
      expect(l.sheetCount(overview: true), 10);
      expect(l.sheetCount(overview: false), 9);
    });

    test('pages cover the whole picture, each overlapping its neighbours', () {
      final l = layout(30, 22, portrait);
      for (final p in l.pages) {
        expect(p.part.left + p.part.width, lessThanOrEqualTo(30 + 1e-9));
        expect(p.part.top + p.part.height, lessThanOrEqualTo(22 + 1e-9));
      }
      final rightmost = l.pages.where((p) => p.col == l.cols - 1).first;
      expect(rightmost.part.left + rightmost.part.width, closeTo(30, 1e-9));
      final bottom = l.pages.last;
      expect(bottom.part.top + bottom.part.height, closeTo(22, 1e-9));
    });

    test('no overlap: pages butt together', () {
      final l = layout(15, 10, portrait.copyWith(overlap: 0));
      expect((l.rows, l.cols), (1, 2));
      expect(l.pages[1].part.left, 7.5);
    });

    test('at the largest margin and overlap every paper still steps on at '
        'least 1 in', () {
      for (final unit in LengthUnit.values) {
        for (final paper in PaperSize.values) {
          for (final o in PrintOrientation.values) {
            final s = PrintSettings.defaults(
              unit,
            ).copyWith(paper: paper, orientation: o, margin: 99, overlap: 99);
            final l = layout(60, 60, s);
            expect(l.overlap, closeTo(s.overlapInches, 1e-9));
            expect([
              l.stepX,
              l.stepY,
            ], everyElement(greaterThanOrEqualTo(PrintLayout.minStep)));
          }
        }
      }
    });

    test('more than 100 sheets is flagged', () {
      final l = layout(120, 120, portrait);
      expect(l.exceedsLimit(overview: false), isTrue);
      expect(layout(16, 20).exceedsLimit(overview: true), isFalse);
    });
  });

  group('leaving out edges', () {
    test('8 × 10 in on Letter: 2 pages, or 1 with 0.25 in left out', () {
      expect(layout(8, 10, portrait).tileCount, 2);
      final l = PrintLayout.of(
        pictureWidth: 8,
        pictureHeight: 10,
        settings: portrait,
        edges: const PrintEdges.all(0.25),
      );
      expect(l.tileCount, 1);
      expect((l.printedWidth, l.printedHeight), (7.5, 9.5));
      // The part is in the whole picture's coordinates, so it prints in the
      // same place relative to the canvas.
      expect(l.pages.single.part, (
        left: 0.25,
        top: 0.25,
        width: 7.5,
        height: 9.5,
      ));
    });

    test(
      '12 in tall, 0.5 in left out: 11 in printed, starting 0.5 in down',
      () {
        final l = PrintLayout.of(
          pictureWidth: 6,
          pictureHeight: 12,
          settings: portrait.copyWith(paper: PaperSize.legal),
          edges: const PrintEdges.all(0.5),
        );
        expect(l.printedHeight, 11);
        expect(l.pages.single.part.top, 0.5);
        expect(l.pages.single.part.height, 11);
      },
    );

    test('tiles step on from the left-out edge', () {
      final l = PrintLayout.of(
        pictureWidth: 16,
        pictureHeight: 20,
        settings: portrait,
        edges: const PrintEdges.all(0.5),
      );
      // 15 × 19 in printed: columns (15 − 0.5) ÷ 7 → 3, rows (19 − 0.5) ÷ 9.5
      // → 2.
      expect((l.rows, l.cols), (2, 3));
      final last = l.pages.last;
      expect(last.part.left, 0.5 + 14);
      expect(last.part.left + last.part.width, closeTo(15.5, 1e-9));
      expect(last.part.top + last.part.height, closeTo(19.5, 1e-9));
    });

    test('each side on its own', () {
      final l = PrintLayout.of(
        pictureWidth: 8,
        pictureHeight: 10,
        settings: portrait,
        edges: const PrintEdges(top: 0.5, right: 0.5),
      );
      expect((l.printedWidth, l.printedHeight), (7.5, 9.5));
      expect(l.pages.single.part, (
        left: 0.0,
        top: 0.5,
        width: 7.5,
        height: 9.5,
      ));
    });

    test('at least 1 in is always printed', () {
      final l = PrintLayout.of(
        pictureWidth: 3,
        pictureHeight: 5,
        settings: portrait,
        edges: const PrintEdges.all(2),
      );
      expect(l.edges, const PrintEdges(top: 2, right: 1, bottom: 2, left: 1));
      expect((l.printedWidth, l.printedHeight), (1.0, 1.0));
      // Uneven sides shrink in proportion.
      expect(
        const PrintEdges(left: 3, right: 1).fit(5, 5),
        const PrintEdges(left: 3, right: 1),
      );
      expect(
        const PrintEdges(left: 6, right: 2).fit(5, 5),
        const PrintEdges(left: 3, right: 1),
      );
      expect(const PrintEdges(top: -1).fit(5, 5), PrintEdges.none);
    });
  });

  group('true size', () {
    test("the longer side is the canvas's", () {
      expect(PrintLayout.trueSize(1, 16, 12), (16.0, 16.0));
      expect(PrintLayout.trueSize(0.5, 16, 12), (8.0, 16.0));
    });

    test('a crop to the canvas, rounded to whole pixels, snaps to it', () {
      // 1378 × 1034 and 1117 × 838: 4:3 to the nearest pixel.
      expect(PrintLayout.trueSize(1378 / 1034, 16, 12), (16.0, 12.0));
      expect(PrintLayout.trueSize(1117 / 838, 12, 16), (16.0, 12.0));
      expect(PrintLayout.trueSize(1034 / 1378, 16, 12), (12.0, 16.0));
      // On Tabloid, landscape, 1 in off the top and bottom: one page.
      final l = PrintLayout.of(
        pictureWidth: 16,
        pictureHeight: 12,
        settings: PrintSettings.defaults(LengthUnit.inches).copyWith(
          paper: PaperSize.tabloid,
          orientation: PrintOrientation.landscape,
        ),
        edges: const PrintEdges(top: 1, bottom: 1),
      );
      expect(l.tileCount, 1);
    });

    test('a different shape keeps its own proportions', () {
      final (w, h) = PrintLayout.trueSize(1.34, 16, 12);
      expect(w, 16);
      expect(h, closeTo(16 / 1.34, 1e-9));
    });
  });

  group('orientation', () {
    test('auto picks the one with fewer pages', () {
      // 18 × 7 in. Portrait (7.5 in wide, step 7): 3 columns × 1 row.
      // Landscape (10 in wide, step 9.5): 2 columns × 1 row.
      final l = layout(18, 7);
      expect(l.landscape, isTrue);
      expect(l.tileCount, 2);
    });

    test('auto keeps portrait on a tie', () {
      final l = layout(6, 6);
      expect(l.landscape, isFalse);
    });

    test('an explicit orientation is kept, even if it takes more pages', () {
      final l = layout(18, 7, portrait);
      expect((l.landscape, l.tileCount), (false, 3));
    });
  });

  group('fit to page', () {
    test('as large as fits; auto takes the larger orientation', () {
      // 4:3 landscape picture on Letter: landscape gives 10 × 7.5 in.
      final l = PrintLayout.fitToPage(4 / 3, letter);
      expect(l.landscape, isTrue);
      expect(l.pictureWidth, closeTo(10, 1e-9));
      expect(l.pictureHeight, closeTo(7.5, 1e-9));
      expect(l.tileCount, 1);
    });

    test('a portrait picture stays portrait', () {
      final l = PrintLayout.fitToPage(3 / 4, letter);
      expect(l.landscape, isFalse);
      expect(l.pictureWidth, closeTo(7.5, 1e-9));
      expect(l.pictureHeight, closeTo(10, 1e-9));
    });

    test('an explicit orientation is kept', () {
      final l = PrintLayout.fitToPage(4 / 3, portrait);
      expect(l.landscape, isFalse);
      expect(l.pictureWidth, closeTo(7.5, 1e-9));
      expect(l.tileCount, 1);
    });

    test('centimetres: A4 with 12 mm margins', () {
      final l = PrintLayout.fitToPage(
        1,
        PrintSettings.defaults(LengthUnit.centimeters),
      );
      expect(l.pictureWidth * 25.4, closeTo(210 - 24, 1e-6));
    });
  });

  test('row letters go on past Z', () {
    expect([0, 1, 25, 26, 27, 51, 52].map(PrintPage.rowLetters), [
      'A',
      'B',
      'Z',
      'AA',
      'AB',
      'AZ',
      'BA',
    ]);
  });
}
