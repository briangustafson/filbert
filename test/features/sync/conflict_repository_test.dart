// DriftConflictRepository (m3-design §7.2) on an in-memory database.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/files/file_store.dart';
import 'package:filbert/features/sync/data/conflicts.dart';
import 'package:filbert/features/sync/data/drift_local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/src/testing/fake_remote_store.dart';
import 'package:sync_engine/sync_engine.dart';

void main() {
  late Directory root;
  late AppDatabase db;
  late DriftLocalStore local;
  late SyncEngine engine;
  late DriftConflictRepository repo;
  const codec = RecordCodec();

  setUp(() {
    root = Directory.systemTemp.createTempSync('filbert_conflicts');
    db = AppDatabase(NativeDatabase.memory());
    local = DriftLocalStore(
      db: db,
      files: LocalFileStore(
        supportDir: Directory('${root.path}/support'),
        cacheDir: Directory('${root.path}/cache'),
      ),
      thumbnail: (_) async => null,
    );
    engine = SyncEngine(
      local: local,
      remote: FakeRemoteStore(),
      deviceId: 'here',
      now: () => 0,
    );
    repo = DriftConflictRepository(
      db: db,
      local: local,
      engine: () => engine,
      deviceName: () => 'Studio Mac',
    );
  });
  tearDown(() async {
    await db.close();
    root.deleteSync(recursive: true);
  });

  SyncRecord project({
    String name = 'Harbour',
    String notes = '',
    bool nameIsDefault = false,
    int updatedAt = 10,
    int? deletedAt,
    String device = 'here',
    String status = 'inProgress',
    String? finalImageId,
  }) => SyncRecord(
    kind: RecordKind.project,
    id: 'p1',
    createdAt: 1,
    updatedAt: updatedAt,
    updatedByDeviceId: device,
    deletedAt: deletedAt,
    fields: {
      'name': name,
      'nameIsDefault': nameIsDefault,
      'size': {'kind': 'physical', 'width': 16, 'height': 20, 'unit': 'in'},
      'startNotes': notes,
      'referenceImageId': null,
      'status': status,
      'finalImageId': finalImageId,
    },
  );

  SyncRecord image({Map<String, Object?> edits = const {'v': 1}}) => SyncRecord(
    kind: RecordKind.image,
    id: 'i1',
    createdAt: 3,
    updatedAt: 20,
    updatedByDeviceId: 'here',
    fields: {
      'projectId': 'p1',
      'blobId': 'b1',
      'mimeType': 'image/jpeg',
      'width': 400,
      'height': 300,
      'source': 'camera',
      'capturedAt': null,
      'edits': edits,
      'derivedFrom': null,
    },
  );

  /// A conflict with [there], pushed by [name].
  Future<void> conflictWith(SyncRecord there, {String? name}) => local.apply(
    LocalBatch()
      ..conflicts.add(
        SyncConflict(
          key: there.key,
          fileId: 'f-${there.id}',
          remoteJson: codec.encodeForPush(there, deviceName: name),
          remoteVersion: 2,
          detectedAt: 1,
        ),
      ),
  );

  test('a project conflict: both versions, the fields that differ', () async {
    await local.apply(LocalBatch()..records.add(project(notes: 'warm')));
    await conflictWith(
      project(name: 'Harbour, evening', updatedAt: 30, device: 'phone'),
      name: 'Pixel 11',
    );

    final view = (await repo.watch().first).single;
    expect(view.title, 'Harbour');
    expect(view.here.deviceName, 'Studio Mac');
    expect(view.there.deviceName, 'Pixel 11');
    expect(view.thereIsNewer, isTrue);
    final detail = view.detail as ProjectConflictDetail;
    expect(detail.fields, [
      (label: 'Name', here: 'Harbour', there: 'Harbour, evening'),
      (label: 'Notes', here: 'warm', there: ''),
    ]);
    expect(detail.referenceChanged, isFalse);
    expect(detail.finalChanged, isFalse);
  });

  test('a project conflict over its status and final painting', () async {
    await local.apply(
      LocalBatch()
        ..records.add(image())
        ..records.add(project(status: 'completed', finalImageId: 'i1')),
    );
    await conflictWith(project(updatedAt: 30, device: 'phone'));

    final detail =
        (await repo.watch().first).single.detail as ProjectConflictDetail;
    expect(detail.fields, [
      (label: 'Status', here: 'Completed', there: 'In progress'),
    ]);
    expect(detail.finalChanged, isTrue);
    expect(detail.hereFinal?.id, 'i1');
    expect(detail.thereFinal, isNull);
    expect(detail.visible, isTrue);
  });

  test('a photo conflict: the same photo with each crop', () async {
    await local.apply(
      LocalBatch()
        ..records.addAll([
          project(),
          image(edits: {'v': 1, 'quarterTurns': 1}),
        ]),
    );
    await conflictWith(image());

    final view = (await repo.watch().first).single;
    expect(view.title, 'Harbour');
    expect(view.there.deviceName, isNull, reason: 'pushed without a name');
    final detail = view.detail as ImageConflictDetail;
    expect(detail.here.edits.quarterTurns, 1);
    expect(detail.there.edits.quarterTurns, 0);
    expect(detail.there.id, detail.here.id);
  });

  test('look-alike versions settle themselves, keeping the newer', () async {
    await local.apply(LocalBatch()..records.add(project(nameIsDefault: true)));
    await conflictWith(project(updatedAt: 30, device: 'phone'));

    expect(await repo.watch().first, isEmpty, reason: 'not shown');
    expect(await repo.resolveInvisible(), 1);
    expect(await local.conflicts(), isEmpty);
    final kept = await local.record((kind: RecordKind.project, id: 'p1'));
    expect(kept!.fields['nameIsDefault'], isFalse, reason: 'the newer one');
  });

  test('a deletion against an edit is shown', () async {
    await local.apply(LocalBatch()..records.add(project(deletedAt: 40)));
    await conflictWith(project(updatedAt: 30, device: 'phone'));
    final view = (await repo.watch().first).single;
    expect(view.here.deleted, isTrue);
    expect(view.thereIsNewer, isFalse);
  });

  test('keeping the other version applies it', () async {
    await local.apply(LocalBatch()..records.add(project()));
    await conflictWith(project(name: 'Harbour, evening', updatedAt: 30));
    await repo.resolve((kind: RecordKind.project, id: 'p1'), keepHere: false);
    final kept = await local.record((kind: RecordKind.project, id: 'p1'));
    expect(kept!.fields['name'], 'Harbour, evening');
    expect(await repo.watch().first, isEmpty);
  });
}
