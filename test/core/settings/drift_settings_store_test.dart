// The remembered folders in DriftSettingsStore (m3-design §3.5, m4-design
// §5.3), on an in-memory database.

import 'package:drift/native.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftSettingsStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftSettingsStore(db);
  });
  tearDown(() => db.close());

  test('the export and hand-off folders are kept apart', () async {
    expect(await store.exportFolder(), isNull);
    expect(await store.aiHandoffFolder(), isNull);
    await store.setExportFolder('/Users/me/Pictures');
    await store.setAiHandoffFolder('/Users/me/Desktop');
    await store.setAiHandoffFolder('/Users/me/Downloads');
    expect(await store.exportFolder(), '/Users/me/Pictures');
    expect(await store.aiHandoffFolder(), '/Users/me/Downloads');
  });
}
