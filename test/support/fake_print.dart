import 'dart:async';
import 'dart:typed_data';

import 'package:filbert/core/units/length_unit.dart';
import 'package:filbert/features/print/data/print_service.dart';
import 'package:filbert/features/print/data/print_settings_store.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:filbert/features/print/domain/print_sheets.dart';

/// Paper settings in memory; [saved] is the last written.
class FakePrintSettingsStore implements PrintSettingsStore {
  FakePrintSettingsStore([this.saved]);

  PrintSettings? saved;

  @override
  Future<PrintSettings> read(LengthUnit defaultUnit) async =>
      saved ?? PrintSettings.defaults(defaultUnit);

  @override
  Future<void> write(PrintSettings settings) async => saved = settings;
}

/// Records prints and saves; the save dialog answers [location].
class FakePrintService implements PrintService {
  FakePrintService({this.location = '/tmp/out.pdf'});

  String? location;
  final dialogs = <String>[];
  final saved = <(Uint8List, String)>[];
  final printed = <(Uint8List, String, double, double)>[];

  @override
  Future<String?> choosePdfLocation(String fileName) async {
    dialogs.add(fileName);
    return location;
  }

  @override
  Future<void> savePdf(Uint8List pdf, String location) async =>
      saved.add((pdf, location));

  @override
  Future<void> printPdf(
    Uint8List pdf, {
    required String name,
    required double paperWidth,
    required double paperHeight,
  }) async => printed.add((pdf, name, paperWidth, paperHeight));
}

/// Stands in for [buildPrintPdf]: records the sheets, returns 3 bytes.
/// [gate], when set, holds each build until it completes.
class FakePdfBuild {
  final builds = <List<Sheet>>[];
  Object? failNext;
  Completer<void>? gate;

  Future<Uint8List> call({
    required List<Sheet> sheets,
    required Uint8List jpeg,
    required double pictureWidth,
    required double pictureHeight,
    String? title,
  }) async {
    builds.add(sheets);
    await gate?.future;
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
    return Uint8List.fromList([1, 2, 3]);
  }
}
