// Migration harness (m1-design §4.1). `dart run drift_dev make-migrations`
// regenerates `generated/` and `lib/core/db/app_database.steps.dart`.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('schemaVersion matches the newest committed schema dump', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    expect(db.schemaVersion, GeneratedHelper.versions.last);
  });

  for (final version in GeneratedHelper.versions) {
    test('database matches schema dump v$version', () async {
      final schema = await verifier.schemaAt(version);
      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, version);
      await db.close();
    });
  }

  test('v1 → v2 keeps the data; images get no derived_from_json', () async {
    const project = v1.ProjectsData(
      id: 'p1',
      createdAt: 1,
      updatedAt: 2,
      updatedByDeviceId: 'd',
      name: 'Still life',
      nameIsDefault: 0,
      sizeKind: 'physical',
      width: 30,
      height: 40,
      unit: 'cm',
      startNotes: 'notes',
      referenceImageId: 'i1',
    );
    const image = v1.ImagesData(
      id: 'i1',
      createdAt: 3,
      updatedAt: 4,
      updatedByDeviceId: 'd',
      projectId: 'p1',
      blobId: 'b1',
      mimeType: 'image/jpeg',
      width: 4000,
      height: 3000,
      source: 'camera',
      capturedAt: 5,
      editsJson: '{"v":1}',
    );
    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, old) {
        batch.insert(old.projects, project);
        batch.insert(old.images, image);
      },
      validateItems: (db) async {
        expect(
          (await db.select(db.projects).get()).single.toJson(),
          project.toJson(),
        );
        final migrated = (await db.select(db.images).get()).single.toJson();
        expect(migrated.remove('derivedFromJson'), isNull);
        expect(migrated, image.toJson());
        expect(await db.select(db.viewPrefs).get(), isEmpty);
      },
    );
  });

  test('v2 → v3 keeps the data; the sync tables start empty', () async {
    const project = v2.ProjectsData(
      id: 'p1',
      createdAt: 1,
      updatedAt: 2,
      updatedByDeviceId: 'd',
      name: 'Still life',
      nameIsDefault: 1,
      sizeKind: 'ratio',
      ratioW: 4,
      ratioH: 5,
      startNotes: '',
    );
    const prefs = v2.ViewPrefsData(
      id: 'v1',
      createdAt: 1,
      updatedAt: 2,
      updatedByDeviceId: 'd',
      projectId: 'p1',
      prefsJson: '{"v":1}',
    );
    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, old) {
        batch.insert(old.projects, project);
        batch.insert(old.viewPrefs, prefs);
      },
      validateItems: (db) async {
        expect(
          (await db.select(db.projects).get()).single.toJson(),
          project.toJson(),
        );
        expect(
          (await db.select(db.viewPrefs).get()).single.toJson(),
          prefs.toJson(),
        );
        expect(await db.select(db.syncState).get(), isEmpty);
        expect(await db.select(db.blobSync).get(), isEmpty);
        expect(await db.select(db.syncConflicts).get(), isEmpty);
      },
    );
  });

  test('v3 → v4 keeps the data; prompts start empty', () async {
    const project = v3.ProjectsData(
      id: 'p1',
      createdAt: 1,
      updatedAt: 2,
      updatedByDeviceId: 'd',
      name: 'Still life',
      nameIsDefault: 1,
      sizeKind: 'none',
      startNotes: 'Warm light',
    );
    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, old) => batch.insert(old.projects, project),
      validateItems: (db) async {
        expect(
          (await db.select(db.projects).get()).single.toJson(),
          project.toJson(),
        );
        expect(await db.select(db.prompts).get(), isEmpty);
      },
    );
  });

  test('v4 → v5: existing projects are in progress, with no final '
      'painting', () async {
    const project = v4.ProjectsData(
      id: 'p1',
      createdAt: 1,
      updatedAt: 2,
      updatedByDeviceId: 'd',
      name: 'Still life',
      nameIsDefault: 1,
      sizeKind: 'none',
      startNotes: 'Warm light',
      referenceImageId: 'i1',
    );
    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 5,
      createOld: v4.DatabaseAtV4.new,
      createNew: v5.DatabaseAtV5.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, old) => batch.insert(old.projects, project),
      validateItems: (db) async {
        final row = (await db.select(db.projects).get()).single;
        expect(row.toJson(), {
          ...project.toJson(),
          'status': 'inProgress',
          'finalImageId': null,
        });
      },
    );
  });

  test('at most one live view_prefs row per project', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    ViewPrefsCompanion row(String id, {int? deletedAt}) =>
        ViewPrefsCompanion.insert(
          id: id,
          createdAt: 1,
          updatedAt: 1,
          updatedByDeviceId: 'd',
          deletedAt: Value(deletedAt),
          projectId: 'p1',
          prefsJson: '{}',
        );
    await db.into(db.viewPrefs).insert(row('a', deletedAt: 5));
    await db.into(db.viewPrefs).insert(row('b'));
    await expectLater(
      db.into(db.viewPrefs).insert(row('c')),
      throwsA(isA<SqliteException>()),
    );
  });
}
