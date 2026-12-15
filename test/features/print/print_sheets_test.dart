// What goes on each sheet (m5-design §4.2–4.4).

import 'package:filbert/core/units/length_unit.dart';
import 'package:filbert/features/print/domain/print_layout.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:filbert/features/print/domain/print_sheets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final letter = PrintSettings.defaults(LengthUnit.inches)
      .copyWith(orientation: PrintOrientation.portrait);

  PrintSheets sheets(
    double w,
    double h, {
    PrintSettings? settings,
    bool overview = true,
    PrintEdges edges = PrintEdges.none,
  }) => PrintSheets.of(
    PrintLayout.of(
      pictureWidth: w,
      pictureHeight: h,
      settings: settings ?? letter,
      edges: edges,
    ),
    unit: (settings ?? letter).unit,
    overview: overview,
    projectName: 'Still life',
    paperLabel: 'Letter',
  );

  List<String> texts(Sheet s) => [
    for (final i in s.items)
      if (i is TextItem) i.text,
  ];
  List<LineItem> ticks(Sheet s) => [
    for (final i in s.items)
      // Ticks are the short lines in the margins, not the ruler's.
      if (i is LineItem && i.width == 0.5) i,
  ];

  test('16 × 20 in: an overview, then 9 pages labelled A1…C3', () {
    final s = sheets(16, 20).sheets;
    expect(s, hasLength(10));
    expect(s.first.isOverview, isTrue);
    expect(s.skip(1).map((s) => s.label), [
      'A1', 'A2', 'A3', 'B1', 'B2', 'B3', 'C1', 'C2', 'C3', //
    ]);
    expect(texts(s[5]), containsAll(['B2', 'Still life · Page 6 of 10']));
    expect(texts(s.first), contains('Still life · Page 1 of 10'));
  });

  test('without the overview the pages are numbered from 1', () {
    final s = sheets(16, 20, overview: false).sheets;
    expect(s, hasLength(9));
    expect(texts(s.first), contains('Still life · Page 1 of 9'));
  });

  test('one page: no overview even when asked; picture at the margin', () {
    final s = sheets(6, 8).sheets;
    expect(s, hasLength(1));
    final picture = s.single.items.whereType<PictureItem>().single;
    expect(picture.dest, (left: 0.5, top: 0.5, width: 6.0, height: 8.0));
    expect(ticks(s.single), isEmpty, reason: 'no neighbours');
    expect(s.single.items.whereType<TriangleItem>(), isEmpty);
  });

  test('ticks and arrows only on sides with a neighbour', () {
    final s = sheets(16, 20, overview: false).sheets;
    // A1: neighbours right and below.
    expect(ticks(s[0]), hasLength(4));
    expect(s[0].items.whereType<TriangleItem>(), hasLength(2));
    // B2, in the middle: all four arrows, ticks right and below.
    expect(s[4].items.whereType<TriangleItem>(), hasLength(4));
    expect(ticks(s[4]), hasLength(4));
    // C3, the last: neighbours left and above only; no ticks.
    expect(ticks(s[8]), isEmpty);
    expect(s[8].items.whereType<TriangleItem>(), hasLength(2));
    expect(texts(s[8]), containsAll(['C2', 'B3']));
  });

  test('a tick marks where the right neighbour\'s picture begins', () {
    final a1 = sheets(16, 20, overview: false).sheets.first;
    // Margin 0.5 + step 7.
    expect(ticks(a1).first.x1, 7.5);
  });

  test('the ruler is on every page with room for it', () {
    final s = sheets(16, 20);
    expect(s.rulerOnTiles, isTrue);
    for (final sheet in s.sheets) {
      expect(
        texts(sheet).where((t) => t.startsWith('This bar should measure 2 in')),
        hasLength(1),
      );
    }
  });

  test('small margins: the ruler is on the overview only', () {
    final s = sheets(16, 20, settings: letter.copyWith(margin: 0.25));
    expect(s.rulerOnTiles, isFalse);
    bool hasRuler(Sheet sheet) =>
        texts(sheet).any((t) => t.startsWith('This bar'));
    expect(hasRuler(s.sheets.first), isTrue);
    expect(s.sheets.skip(1).where(hasRuler), isEmpty);
  });

  test('centimetres: a 5 cm ruler', () {
    final cm = PrintSettings.defaults(LengthUnit.centimeters);
    final s = sheets(30, 40, settings: cm);
    expect(
      texts(s.sheets.last),
      contains('This bar should measure 5 cm. If not, print at 100%.'),
    );
  });

  test('the overview names each side left out when they differ', () {
    final s = sheets(
      16,
      20,
      edges: const PrintEdges(top: 0.5, left: 0.25),
    ).sheets.first;
    expect(
      texts(s),
      contains('Left out of the picture: top 0.5 in, left 0.25 in.'),
    );
    final picture = s.items.whereType<PictureItem>().single;
    expect(picture.source, (left: 0.25, top: 0.5, width: 15.75, height: 19.5));
  });

  test('the overview says what prints, and edges left out', () {
    final s = sheets(16, 20, edges: const PrintEdges.all(0.5)).sheets.first;
    expect(
      texts(s),
      containsAll([
        'Prints 15 × 19 in on Letter, portrait: 6 pages, 2 × 3 '
            '(rows × columns).',
        '0.5 in of the picture is left out on each side.',
      ]),
    );
    // Its picture is the printed part only.
    final picture = s.items.whereType<PictureItem>().single;
    expect(picture.source, (left: 0.5, top: 0.5, width: 15.0, height: 19.0));
    expect(
      s.items.whereType<RectItem>().where((r) => r.stroke != null),
      hasLength(6),
    );
  });

  test('lengths are formatted briefly', () {
    expect(PrintSheets.formatLength(16, LengthUnit.inches), '16');
    expect(PrintSheets.formatLength(7.5, LengthUnit.inches), '7.5');
    expect(PrintSheets.formatLength(7.625, LengthUnit.inches), '7.63');
    expect(PrintSheets.formatLength(10 / 2.54, LengthUnit.centimeters), '10');
  });
}
