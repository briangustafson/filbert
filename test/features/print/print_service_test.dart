// MacPrintService (m5-design §5.2, §5.3) with fake dialogs: the print
// dialog gets the paper in points; Save PDF… opens in the export folder,
// writes the file and remembers its folder.

import 'dart:io';
import 'dart:typed_data';

import 'package:filbert/core/settings/app_settings.dart';
import 'package:filbert/features/print/data/print_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import '../../support/fake_settings.dart';

void main() {
  late FakeSettingsStore settings;
  final pdf = Uint8List.fromList([1, 2, 3]);

  setUp(() => settings = FakeSettingsStore(const AppSettings()));

  test('Print… opens the print dialog with the paper in points', () async {
    final calls = <(Uint8List, String, PdfPageFormat)>[];
    final service = MacPrintService(
      settings,
      print: (pdf, name, format) async {
        calls.add((pdf, name, format));
        return true;
      },
    );
    await service.printPdf(
      pdf,
      name: 'Still life print.pdf',
      paperWidth: 11,
      paperHeight: 8.5,
    );
    final (bytes, name, format) = calls.single;
    expect(bytes, pdf);
    expect(name, 'Still life print.pdf');
    expect((format.width, format.height), (792.0, 612.0));
    expect(format.marginLeft, 0);
    expect(format.marginTop, 0);
  });

  test('a cancelled print dialog is not an error', () async {
    final service = MacPrintService(settings, print: (_, _, _) async => false);
    await service.printPdf(pdf, name: 'x', paperWidth: 8.5, paperHeight: 11);
  });

  test('Save PDF… opens in the export folder and remembers it', () async {
    final folder = await Directory.systemTemp.createTemp('filbert-print');
    addTearDown(() => folder.delete(recursive: true));
    await settings.setExportFolder('/somewhere');
    final asked = <(String, String?)>[];
    final service = MacPrintService(
      settings,
      dialog: ({required suggestedName, initialDirectory}) async {
        asked.add((suggestedName, initialDirectory));
        return '${folder.path}/out.pdf';
      },
    );
    final location = await service.choosePdfLocation('Still life print.pdf');
    expect(asked.single, ('Still life print.pdf', '/somewhere'));
    await service.savePdf(pdf, location!);
    expect(File(location).readAsBytesSync(), pdf);
    expect(await settings.exportFolder(), folder.path);
  });
}
