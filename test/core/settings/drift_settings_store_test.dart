// The remembered folders in DriftSettingsStore (m3-design §3.5, m4-design
// §5.3), on an in-memory database.

import 'package:drift/native.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/db/app_meta_keys.dart';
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

  test('the project filter defaults to All and is kept', () async {
    expect((await store.watch().first).projectFilter, ProjectFilter.all);
    await store.setProjectFilter(ProjectFilter.completed);
    expect((await store.watch().first).projectFilter, ProjectFilter.completed);
    await store.setProjectFilter(ProjectFilter.todo);
    expect((await store.watch().first).projectFilter, ProjectFilter.todo);
  });

  test('an unknown project filter reads as All', () async {
    await db
        .into(db.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(key: AppMetaKeys.projectFilter, value: 'x'),
        );
    expect((await store.watch().first).projectFilter, ProjectFilter.all);
  });
}
