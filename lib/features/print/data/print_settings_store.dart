import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/app_meta_keys.dart';
import '../domain/print_settings.dart';

part 'print_settings_store.g.dart';

/// The paper settings remembered on this device (m5-design §3.5). Local
/// only, never synced.
abstract interface class PrintSettingsStore {
  /// The saved settings; before any are saved, the defaults for
  /// [defaultUnit].
  Future<PrintSettings> read(LengthUnit defaultUnit);

  Future<void> write(PrintSettings settings);
}

class DriftPrintSettingsStore implements PrintSettingsStore {
  DriftPrintSettingsStore(this._db);

  final AppDatabase _db;

  @override
  Future<PrintSettings> read(LengthUnit defaultUnit) async {
    final row = await (_db.select(
      _db.appMeta,
    )..where((m) => m.key.equals(AppMetaKeys.printPaper))).getSingleOrNull();
    Object? json;
    try {
      json = row == null ? null : jsonDecode(row.value);
    } on FormatException {
      json = null;
    }
    return PrintSettings.fromJson(json, defaultUnit);
  }

  @override
  Future<void> write(PrintSettings settings) => _db
      .into(_db.appMeta)
      .insertOnConflictUpdate(
        AppMetaCompanion.insert(
          key: AppMetaKeys.printPaper,
          value: jsonEncode(settings.toJson()),
        ),
      );
}

@Riverpod(keepAlive: true)
PrintSettingsStore printSettingsStore(Ref ref) =>
    DriftPrintSettingsStore(ref.watch(databaseProvider));
