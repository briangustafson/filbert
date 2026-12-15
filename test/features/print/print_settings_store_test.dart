// The paper settings in app_meta (m5-design §3.5), on an in-memory database.

import 'package:drift/native.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/db/app_meta_keys.dart';
import 'package:filbert/features/print/data/print_settings_store.dart';
import 'package:filbert/features/print/domain/paper_size.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftPrintSettingsStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftPrintSettingsStore(db);
  });
  tearDown(() => db.close());

  test('defaults for the given unit until something is saved', () async {
    expect(
      await store.read(LengthUnit.centimeters),
      PrintSettings.defaults(LengthUnit.centimeters),
    );
  });

  test('saved settings come back, in their own unit', () async {
    final s = PrintSettings.defaults(LengthUnit.inches)
        .copyWith(paper: PaperSize.a3, overview: false);
    await store.write(s);
    await store.write(s.copyWith(margin: 1));
    expect(await store.read(LengthUnit.centimeters), s.copyWith(margin: 1));
  });

  test('a damaged value reads as the defaults', () async {
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(key: AppMetaKeys.printPaper, value: '{oops'),
        );
    expect(
      await store.read(LengthUnit.inches),
      PrintSettings.defaults(LengthUnit.inches),
    );
  });
}
