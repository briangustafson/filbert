import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/settings/app_settings.dart';
import '../domain/print_sheets.dart';
import 'print_pdf_builder.dart';

part 'print_service.g.dart';

/// Where a print's PDF goes (m5-design §5): the print dialog, or a file.
abstract interface class PrintService {
  /// Opens the print dialog with [pdf], whose pages are [paperWidth] ×
  /// [paperHeight] inches. Completes when the dialog closes, printed or
  /// cancelled.
  Future<void> printPdf(
    Uint8List pdf, {
    required String name,
    required double paperWidth,
    required double paperHeight,
  });

  /// A save dialog for [fileName]: the path chosen, or null if cancelled.
  Future<String?> choosePdfLocation(String fileName);

  Future<void> savePdf(Uint8List pdf, String location);
}

/// Opens a save dialog: the path chosen, or null if cancelled.
typedef PdfSaveDialog = Future<String?> Function({
  required String suggestedName,
  String? initialDirectory,
});

Future<String?> _pdfSaveDialog({
  required String suggestedName,
  String? initialDirectory,
}) async => (await getSaveLocation(
  suggestedName: suggestedName,
  initialDirectory: initialDirectory,
  confirmButtonText: 'Save',
  acceptedTypeGroups: const [
    XTypeGroup(
      label: 'PDF',
      extensions: ['pdf'],
      uniformTypeIdentifiers: ['com.adobe.pdf'],
    ),
  ],
))?.path;

/// Opens the system print dialog with a PDF of pages in [format]; false if
/// cancelled.
typedef PrintDialog = Future<bool> Function(
  Uint8List pdf,
  String name,
  PdfPageFormat format,
);

Future<bool> _printingDialog(
  Uint8List pdf,
  String name,
  PdfPageFormat format,
) => Printing.layoutPdf(
  onLayout: (_) async => pdf,
  name: name,
  format: format,
  // The pages are laid out for this paper; changing paper in the dialog
  // doesn't lay them out again.
  dynamicLayout: false,
);

/// The Mac's (m5-design §5.2, §5.3): Print… opens the Mac's print dialog
/// (`printing`); Save PDF… opens a save dialog in the folder Save to file
/// last used (m3-design §3.5) and remembers the folder.
class MacPrintService implements PrintService {
  MacPrintService(
    this._settings, {
    this._dialog = _pdfSaveDialog,
    this._print = _printingDialog,
  });

  final SettingsStore _settings;
  final PdfSaveDialog _dialog;
  final PrintDialog _print;

  @override
  Future<void> printPdf(
    Uint8List pdf, {
    required String name,
    required double paperWidth,
    required double paperHeight,
  }) async {
    // The paper in the layout's orientation, in points, without margins:
    // they're drawn on the pages.
    final format = PdfPageFormat(
      paperWidth * PdfPageFormat.inch,
      paperHeight * PdfPageFormat.inch,
    );
    await _print(pdf, name, format);
  }

  @override
  Future<String?> choosePdfLocation(String fileName) async {
    final home = Platform.environment['HOME'];
    return _dialog(
      suggestedName: fileName,
      initialDirectory:
          await _settings.exportFolder() ??
          (home == null ? null : '$home/Documents'),
    );
  }

  @override
  Future<void> savePdf(Uint8List pdf, String location) async {
    await File(location).writeAsBytes(pdf, flush: true);
    await _settings.setExportFolder(File(location).parent.path);
  }
}

@Riverpod(keepAlive: true)
PrintService printService(Ref ref) =>
    MacPrintService(ref.watch(settingsStoreProvider));

/// Builds a print's PDF; [buildPrintPdf], replaced in tests.
typedef PrintPdfBuild = Future<Uint8List> Function({
  required List<Sheet> sheets,
  required Uint8List jpeg,
  required double pictureWidth,
  required double pictureHeight,
  String? title,
});

@Riverpod(keepAlive: true)
PrintPdfBuild printPdfBuild(Ref ref) =>
    ({
      required sheets,
      required jpeg,
      required pictureWidth,
      required pictureHeight,
      title,
    }) => buildPrintPdf(
      sheets: sheets,
      jpeg: jpeg,
      pictureWidth: pictureWidth,
      pictureHeight: pictureHeight,
      title: title,
    );
