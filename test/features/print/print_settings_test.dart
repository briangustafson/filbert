// Remembered paper settings (m5-design §3.5).

import 'package:filbert/core/units/length_unit.dart';
import 'package:filbert/features/print/domain/paper_size.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults follow the unit', () {
    final inches = PrintSettings.defaults(LengthUnit.inches);
    expect(
      (inches.paper, inches.orientation, inches.margin, inches.overlap),
      (PaperSize.letter, PrintOrientation.auto, 0.5, 0.5),
    );
    expect(inches.overview, isTrue);
    final cm = PrintSettings.defaults(LengthUnit.centimeters);
    expect((cm.paper, cm.margin, cm.overlap), (PaperSize.a4, 1.2, 1.2));
    expect(cm.marginInches * 25.4, closeTo(12, 1e-9));
  });

  test('writes the documented format and reads it back', () {
    final s = PrintSettings.defaults(LengthUnit.inches).copyWith(
      paper: PaperSize.tabloid,
      orientation: PrintOrientation.landscape,
      margin: 0.75,
      overlap: 1,
      overview: false,
    );
    expect(s.toJson(), {
      'paper': 'tabloid',
      'orientation': 'landscape',
      'margin': 0.75,
      'overlap': 1.0,
      'unit': 'in',
      'overview': false,
    });
    expect(PrintSettings.fromJson(s.toJson(), LengthUnit.centimeters), s);
  });

  test('missing or unknown values take the defaults of the stored unit', () {
    expect(
      PrintSettings.fromJson(null, LengthUnit.centimeters),
      PrintSettings.defaults(LengthUnit.centimeters),
    );
    final s = PrintSettings.fromJson({
      'paper': 'b5',
      'orientation': 'sideways',
      'margin': 9.0, // over the 2 in limit
      'overlap': -1,
      'unit': 'in',
      'overview': 'yes',
    }, LengthUnit.centimeters);
    expect(s, PrintSettings.defaults(LengthUnit.inches));
  });

  test('copyWith keeps margin and overlap within their limits', () {
    final s = PrintSettings.defaults(LengthUnit.centimeters);
    expect(s.copyWith(margin: 0.1).margin, 0.6);
    expect(s.copyWith(margin: 9).margin, 5);
    expect(s.copyWith(overlap: -2).overlap, 0);
    expect(s.copyWith(overlap: 9).overlap, 5);
  });
}
