import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:filbert/core/clock/clock.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/device/device_info.dart';
import 'package:filbert/core/files/file_store.dart';
import 'package:filbert/core/ids/id_generator.dart';
import 'package:filbert/core/imaging/image_metadata.dart';
import 'package:filbert/features/photos/data/image_repository.dart';
import 'package:filbert/features/photos/data/photo_source.dart';
import 'package:filbert/features/photos/domain/project_image.dart';
import 'package:filbert/features/projects/data/project_repository.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

/// Hands out queued ids first, then real UUIDv7s.
class _QueuedIds implements IdGenerator {
  _QueuedIds(this._fallback);

  final IdGenerator _fallback;
  final queue = <String>[];

  @override
  String newId() => queue.isEmpty ? _fallback.newId() : queue.removeAt(0);
}

void main() {
  late Directory root;
  late Directory picked;
  late AppDatabase db;
  late FakeClock clock;
  late _QueuedIds ids;
  late LocalFileStore files;
  late DriftProjectRepository projects;
  late DriftImageRepository images;
  late String projectId;

  final start = DateTime.utc(2026, 11, 15, 12);
  const device = StoredDeviceInfo(deviceId: 'device-a');

  setUp(() async {
    root = Directory.systemTemp.createTempSync('filbert_images');
    picked = Directory('${root.path}/picked')..createSync();
    db = AppDatabase(NativeDatabase.memory());
    clock = FakeClock(start);
    ids = _QueuedIds(UuidV7IdGenerator(clock));
    files = LocalFileStore(
      supportDir: Directory('${root.path}/support'),
      cacheDir: Directory('${root.path}/cache'),
    );
    projects = DriftProjectRepository(
      db: db,
      clock: clock,
      ids: ids,
      device: device,
    );
    images = DriftImageRepository(
      db: db,
      files: files,
      metadata: const PlatformImageMetadataReader(),
      clock: clock,
      ids: ids,
      device: device,
    );
    projectId = (await projects.create()).id;
  });

  tearDown(() async {
    await db.close();
    root.deleteSync(recursive: true);
  });

  PickedPhoto photo(
    String fixture, {
    String? as,
    ImageOrigin origin = ImageOrigin.device,
  }) =>
      PickedPhoto(path: copyFixture(fixture, picked, as).path, origin: origin);

  Future<List<ProjectImage>> live() => images.watchForProject(projectId).first;
  Future<String?> referenceId() async =>
      (await projects.watch(projectId).first)!.referenceImageId;
  List<String> blobFiles() {
    final dir = Directory('${root.path}/support/blobs');
    return dir.existsSync()
        ? dir.listSync().map((e) => e.uri.pathSegments.last).toList()
        : [];
  }

  void tick() => clock.advance(const Duration(minutes: 1));

  Future<ProjectImage> importOne(
    String fixture, {
    bool asReference = false,
  }) async {
    final result = await images.import(projectId, [
      photo(fixture),
    ], asReference: asReference);
    return (result.single as ImportSuccess).image;
  }

  group('importDerived', () {
    test('adds the export as a derived photo and keeps the file', () async {
      tick();
      // An export with EXIF (a capture time) still gets none.
      final export = copyFixture('orientation_6.jpg', picked, 'export.jpg');
      const json = '{"v":1,"imageId":"x","edits":{},"aids":{"tone":"gray"}}';
      final image = await images.importDerived(
        projectId,
        export,
        derivedFromJson: json,
      );
      expect(image.origin, ImageOrigin.derived);
      expect(image.capturedAt, isNull);
      expect(image.edits, Edits.none);
      expect((image.width, image.height), (30, 40));
      expect(export.existsSync(), isTrue, reason: 'the export stays cached');
      expect(
        files.blobFile(image.blobId, 'jpg').readAsBytesSync(),
        export.readAsBytesSync(),
      );
      final row = await (db.select(
        db.images,
      )..where((t) => t.id.equals(image.id))).getSingle();
      expect(row.derivedFromJson, json);
      expect((await live()).first, image, reason: 'newest first');
    });

    test('a deleted project throws', () async {
      await projects.delete(projectId);
      final export = copyFixture('no_exif.jpg', picked, 'export.jpg');
      await expectLater(
        images.importDerived(projectId, export, derivedFromJson: '{}'),
        throwsA(isA<ProjectNotFoundException>()),
      );
    });

    test('an unreadable file throws and leaves no blob', () async {
      final export = copyFixture('not_an_image.txt', picked, 'export.jpg');
      await expectLater(
        images.importDerived(projectId, export, derivedFromJson: '{}'),
        throwsA(anything),
      );
      expect(blobFiles(), isEmpty);
    });
  });

  group('import', () {
    test('stores the original and records metadata', () async {
      tick();
      final results = await images.import(projectId, [
        photo('orientation_6.jpg', origin: ImageOrigin.camera),
      ]);

      final image = (results.single as ImportSuccess).image;
      expect(image.projectId, projectId);
      expect(image.mimeType, 'image/jpeg');
      expect((image.width, image.height), (30, 40));
      expect(image.origin, ImageOrigin.camera);
      expect(image.capturedAt, DateTime(2026, 3, 5, 14).toUtc());
      expect(image.edits, Edits.none);
      expect(image.createdAt, start.add(const Duration(minutes: 1)));
      expect(image.updatedByDeviceId, 'device-a');

      final blob = files.blobFile(image.blobId, 'jpg');
      expect(
        blob.readAsBytesSync(),
        fixtureImage('orientation_6.jpg').readAsBytesSync(),
        reason: 'original stored byte-for-byte',
      );
      expect(await live(), [image]);
    });

    test('the source\'s date fills in only when the file has none', () async {
      final googleDate = DateTime.utc(2026, 10, 4, 15, 20);
      PickedPhoto fromGoogle(String fixture) {
        final p = photo(fixture, origin: ImageOrigin.googlePhotos);
        return PickedPhoto(
          path: p.path,
          origin: p.origin,
          capturedAt: googleDate,
        );
      }

      final results = await images.import(projectId, [
        fromGoogle('no_exif.jpg'),
        fromGoogle('orientation_6.jpg'),
      ]);
      final [undated, dated] = [
        for (final r in results) (r as ImportSuccess).image,
      ];
      expect(undated.origin, ImageOrigin.googlePhotos);
      expect(undated.capturedAt, googleDate);
      expect(dated.capturedAt, DateTime(2026, 3, 5, 14).toUtc());
    });

    test('deletes the picked temp files', () async {
      final p = photo('no_exif.jpg');
      await images.import(projectId, [p]);
      expect(File(p.path).existsSync(), isFalse);
    });

    test("never deletes the user's own file (macOS picker)", () async {
      final p = photo('no_exif.jpg');
      final own = PickedPhoto(path: p.path, origin: p.origin, temporary: false);
      final result = await images.import(projectId, [own]);
      expect(result.single, isA<ImportSuccess>());
      expect(File(p.path).existsSync(), isTrue);
    });

    test('updates the project timestamp', () async {
      tick();
      await importOne('plain.png');
      final project = (await projects.watch(projectId).first)!;
      expect(project.updatedAt, start.add(const Duration(minutes: 1)));
      expect(project.referenceImageId, isNull);
    });

    test('keeps the format: stored with its extension', () async {
      final png = await importOne('plain.png');
      final jpg = await importOne('no_exif.jpg');
      expect(png.mimeType, 'image/png');
      expect(jpg.mimeType, 'image/jpeg');
      expect(
        blobFiles(),
        unorderedEquals(['${png.blobId}.png', '${jpg.blobId}.jpg']),
      );
    });

    test('HEIC is stored as-is', () async {
      final heic = await importOne('landscape.heic');
      expect(heic.mimeType, 'image/heic');
      expect(
        files.blobFile(heic.blobId, 'heic').readAsBytesSync(),
        fixtureImage('landscape.heic').readAsBytesSync(),
      );
    }, skip: heicSkip);

    test('a bad file fails alone; others still import', () async {
      final bad = photo('not_an_image.txt');
      final results = await images.import(projectId, [
        photo('no_exif.jpg'),
        bad,
        photo('plain.png'),
      ]);

      expect(results.map((r) => r.runtimeType), [
        ImportSuccess,
        ImportFailure,
        ImportSuccess,
      ]);
      expect(
        (results[1] as ImportFailure).error,
        isA<UnsupportedImageException>(),
      );
      expect(File(bad.path).existsSync(), isFalse, reason: 'temp cleaned up');
      expect(await live(), hasLength(2));
      expect(blobFiles(), hasLength(2));
    });

    test('a failed database insert removes the copied blob', () async {
      ids.queue.addAll(['blob-1', 'image-1', 'blob-2', 'image-1']);
      final results = await images.import(projectId, [
        photo('no_exif.jpg', as: 'a.jpg'),
        photo('no_exif.jpg', as: 'b.jpg'),
      ]);

      expect(results.first, isA<ImportSuccess>());
      expect(results.last, isA<ImportFailure>());
      expect(blobFiles(), ['blob-1.jpg']);
      expect(File('${picked.path}/b.jpg').existsSync(), isFalse);
    });

    test('into a deleted or missing project throws', () async {
      await projects.delete(projectId);
      await expectLater(
        images.import(projectId, [photo('no_exif.jpg')]),
        throwsA(isA<ProjectNotFoundException>()),
      );
      await expectLater(
        images.import('missing', [photo('no_exif.jpg', as: 'x.jpg')]),
        throwsA(isA<ProjectNotFoundException>()),
      );
      expect(blobFiles(), isEmpty);
    });

    test('as reference sets the pointer in the same step', () async {
      final image = await importOne('no_exif.jpg', asReference: true);
      expect(await referenceId(), image.id);
    });

    test('as reference requires exactly one photo', () async {
      await expectLater(
        images.import(projectId, [
          photo('no_exif.jpg'),
          photo('plain.png'),
        ], asReference: true),
        throwsArgumentError,
      );
    });
  });

  group('watchForProject', () {
    test('newest first, live only, this project only', () async {
      final a = await importOne('no_exif.jpg');
      tick();
      final b = await importOne('plain.png');
      tick();
      final c = await importOne('orientation_1_offset.jpg');
      await images.delete(b.id);

      final other = (await projects.create()).id;
      await images.import(other, [photo('orientation_8.jpg')]);

      expect([for (final i in await live()) i.id], [c.id, a.id]);
    });
  });

  group('watchCovers', () {
    Future<Map<String, String>> covers() async => {
      for (final MapEntry(:key, :value)
          in (await images.watchCovers().first).entries)
        key: value.id,
    };

    test('the reference if there is one, else the newest photo', () async {
      tick();
      final older = await importOne('plain.png');
      tick();
      // Neither has a capture time, so the later one added is newer.
      final newer = await importOne('no_exif.jpg');
      expect(await covers(), {projectId: newer.id});

      await images.setAsReference(projectId, older.id);
      expect(await covers(), {projectId: older.id}, reason: 'the reference');

      await images.delete(older.id);
      expect(await covers(), {projectId: newer.id});
    });

    test('the final painting comes before the reference', () async {
      final reference = await importOne('plain.png', asReference: true);
      final painting = await importOne('no_exif.jpg');
      tick();
      await importOne('orientation_1_offset.jpg');
      await images.setAsFinal(projectId, painting.id);
      expect(await covers(), {projectId: painting.id});

      await images.delete(painting.id);
      expect(await covers(), {projectId: reference.id}, reason: 'deleted');
    });

    group('coverOf', () {
      ProjectImage photo(
        String id, {
        DateTime? taken,
        required DateTime added,
      }) => ProjectImage(
        id: id,
        projectId: 'p',
        blobId: 'b-$id',
        mimeType: 'image/jpeg',
        width: 1,
        height: 1,
        origin: ImageOrigin.camera,
        capturedAt: taken,
        edits: Edits.none,
        createdAt: added,
        updatedAt: added,
        updatedByDeviceId: 'd',
      );

      test('the most recently taken, not the most recently added', () {
        final takenLast = photo(
          'a',
          taken: DateTime.utc(2026, 6),
          added: DateTime.utc(2026, 1),
        );
        final addedLast = photo(
          'b',
          taken: DateTime.utc(2026, 2),
          added: DateTime.utc(2026, 11),
        );
        expect(coverOf([addedLast, takenLast], null), takenLast);
      });

      test('a photo without a capture time counts from when it was added', () {
        final screenshot = photo('a', added: DateTime.utc(2026, 7));
        final older = photo(
          'b',
          taken: DateTime.utc(2026, 6),
          added: DateTime.utc(2026, 8),
        );
        expect(coverOf([older, screenshot], null), screenshot);
      });

      test('the reference wins', () {
        final reference = photo('a', added: DateTime.utc(2026, 1));
        final newer = photo('b', added: DateTime.utc(2026, 11));
        expect(coverOf([newer, reference], 'a'), reference);
      });

      test('the final painting wins over the reference', () {
        final reference = photo('a', added: DateTime.utc(2026, 1));
        final painting = photo('b', added: DateTime.utc(2026, 2));
        final newer = photo('c', added: DateTime.utc(2026, 11));
        final all = [newer, painting, reference];
        expect(coverOf(all, 'a', finalImageId: 'b'), painting);
        expect(coverOf(all, 'a', finalImageId: 'a'), reference);
        expect(
          coverOf([newer, reference], 'a', finalImageId: 'b'),
          reference,
          reason: 'not live: passed over',
        );
      });
    });

    test('skips deleted projects and projects without photos', () async {
      final empty = (await projects.create()).id;
      final other = (await projects.create()).id;
      await images.import(other, [photo('plain.png')]);
      await importOne('no_exif.jpg');
      await projects.delete(projectId);

      final result = await covers();
      expect(result.keys, [other]);
      expect(result.containsKey(empty), isFalse);
    });
  });

  group('reference rules', () {
    test('set, replace, and remove keep images in the project', () async {
      final first = await importOne('no_exif.jpg');
      final second = await importOne('plain.png');

      await images.setAsReference(projectId, first.id);
      expect(await referenceId(), first.id);

      // Replace: the old reference stays in the project.
      await images.setAsReference(projectId, second.id);
      expect(await referenceId(), second.id);

      // Remove: clears the pointer; the image stays.
      await images.setAsReference(projectId, null);
      expect(await referenceId(), isNull);
      expect(await live(), hasLength(2));
    });

    test('setting the reference stamps the project', () async {
      final image = await importOne('no_exif.jpg');
      tick();
      await images.setAsReference(projectId, image.id);
      final project = (await projects.watch(projectId).first)!;
      expect(project.updatedAt, start.add(const Duration(minutes: 1)));
    });

    test('rejects images from another project, deleted, or missing', () async {
      final other = (await projects.create()).id;
      final foreign =
          ((await images.import(other, [photo('plain.png')])).single
                  as ImportSuccess)
              .image;
      final deleted = await importOne('no_exif.jpg');
      await images.delete(deleted.id);

      await expectLater(
        images.setAsReference(projectId, foreign.id),
        throwsArgumentError,
      );
      await expectLater(
        images.setAsReference(projectId, deleted.id),
        throwsA(isA<ImageNotFoundException>()),
      );
      await expectLater(
        images.setAsReference(projectId, 'missing'),
        throwsA(isA<ImageNotFoundException>()),
      );
      expect(await referenceId(), isNull);
    });

    test(
      'deleting the reference keeps the pointer; restore brings it back',
      () async {
        final image = await importOne('no_exif.jpg', asReference: true);
        await images.delete(image.id);
        expect(await referenceId(), image.id);
        expect(await live(), isEmpty);

        await images.restore(image.id);
        expect(await referenceId(), image.id);
        expect(await live(), hasLength(1));
      },
    );

    test('a new reference while the old one is deleted wins', () async {
      final old = await importOne('no_exif.jpg', asReference: true);
      await images.delete(old.id);
      final replacement = await importOne('plain.png', asReference: true);
      await images.restore(old.id);

      expect(await referenceId(), replacement.id);
      expect(await live(), hasLength(2));
    });
  });

  group('final painting rules (m7-design §3.3)', () {
    Future<Project> project() async => (await projects.watch(projectId).first)!;

    test('set, replace and clear; the status stays', () async {
      final first = await importOne('no_exif.jpg');
      final second = await importOne('plain.png');

      await images.setAsFinal(projectId, first.id);
      expect((await project()).finalImageId, first.id);
      await images.setAsFinal(projectId, second.id);
      expect((await project()).finalImageId, second.id);
      await images.setAsFinal(projectId, null);
      expect((await project()).finalImageId, isNull);
      expect((await project()).status, ProjectStatus.todo);
      expect(await live(), hasLength(2));
    });

    test(
      'stamps the project once; the same photo again writes nothing',
      () async {
        final image = await importOne('no_exif.jpg');
        tick();
        await images.setAsFinal(projectId, image.id);
        final stamped = (await project()).updatedAt;
        expect(stamped, start.add(const Duration(minutes: 1)));
        tick();
        await images.setAsFinal(projectId, image.id);
        expect((await project()).updatedAt, stamped);
      },
    );

    test('rejects images from another project, deleted, or missing', () async {
      final other = (await projects.create()).id;
      final foreign =
          ((await images.import(other, [photo('plain.png')])).single
                  as ImportSuccess)
              .image;
      final deleted = await importOne('no_exif.jpg');
      await images.delete(deleted.id);

      await expectLater(
        images.setAsFinal(projectId, foreign.id),
        throwsArgumentError,
      );
      await expectLater(
        images.setAsFinal(projectId, deleted.id),
        throwsA(isA<ImageNotFoundException>()),
      );
      await expectLater(
        images.setAsFinal(projectId, 'missing'),
        throwsA(isA<ImageNotFoundException>()),
      );
      expect((await project()).finalImageId, isNull);
    });

    test('deleting it keeps the pointer; a new one meanwhile wins', () async {
      final old = await importOne('no_exif.jpg');
      await images.setAsFinal(projectId, old.id);
      await images.delete(old.id);
      expect((await project()).finalImageId, old.id);
      await images.restore(old.id);
      expect((await project()).finalImageId, old.id, reason: 'restored');

      await images.delete(old.id);
      final replacement = await importOne('plain.png');
      await images.setAsFinal(projectId, replacement.id);
      await images.restore(old.id);
      expect((await project()).finalImageId, replacement.id);
    });
  });

  group('edit history', () {
    /// A distinct crop for each n.
    Edits crop(int n) => Edits(
      crop: CropEdit(
        quad: [
          NormPoint(0.001 * n, 0),
          const NormPoint(1, 0),
          const NormPoint(1, 1),
          const NormPoint(0, 1),
        ],
      ),
    );

    late ProjectImage image;
    setUp(() async => image = await importOne('no_exif.jpg'));

    Future<Edits> edits() async =>
        (await live()).singleWhere((i) => i.id == image.id).edits;
    Future<EditHistory> history() => images.watchHistory(image.id).first;

    test('a new image has nothing to undo or redo', () async {
      expect(await history(), EditHistory.empty);
    });

    test('push, undo, redo', () async {
      await images.setEdits(image.id, crop(1));
      await images.setEdits(image.id, crop(2));
      expect(await edits(), crop(2));
      expect(await history(), const EditHistory(canUndo: true, canRedo: false));

      await images.undo(image.id);
      expect(await edits(), crop(1));
      expect(await history(), const EditHistory(canUndo: true, canRedo: true));

      await images.undo(image.id);
      expect(await edits(), Edits.none);
      expect(await history(), const EditHistory(canUndo: false, canRedo: true));

      await images.undo(image.id); // nothing left: no-op
      expect(await edits(), Edits.none);

      await images.redo(image.id);
      await images.redo(image.id);
      expect(await edits(), crop(2));
      await images.redo(image.id); // nothing left: no-op
      expect(await edits(), crop(2));
      expect(await history(), const EditHistory(canUndo: true, canRedo: false));
    });

    test('a new edit after undoing discards the redo tail', () async {
      await images.setEdits(image.id, crop(1));
      await images.setEdits(image.id, crop(2));
      await images.undo(image.id);
      await images.setEdits(image.id, crop(3));

      expect(await history(), const EditHistory(canUndo: true, canRedo: false));
      await images.undo(image.id);
      expect(await edits(), crop(1), reason: 'crop(2) is gone');
    });

    test('keeps the last ${DriftImageRepository.maxUndoSteps} steps', () async {
      const n = DriftImageRepository.maxUndoSteps + 10;
      for (var i = 1; i <= n; i++) {
        await images.setEdits(image.id, crop(i));
      }
      var undone = 0;
      while ((await history()).canUndo) {
        await images.undo(image.id);
        undone++;
      }
      expect(undone, DriftImageRepository.maxUndoSteps);
      expect(await edits(), crop(n - DriftImageRepository.maxUndoSteps));
      final rows = await (db.select(
        db.imageEditHistory,
      )..where((h) => h.imageId.equals(image.id))).get();
      expect(rows, hasLength(DriftImageRepository.maxUndoSteps + 1));
    });

    test('revert is an edit that can be undone', () async {
      await images.setEdits(image.id, crop(1));
      await images.revert(image.id);
      expect(await edits(), Edits.none);

      await images.undo(image.id);
      expect(await edits(), crop(1));
      await images.redo(image.id);
      expect(await edits(), Edits.none);
    });

    test('unchanged edits and reverting an original are no-ops', () async {
      await images.revert(image.id);
      expect(await history(), EditHistory.empty);
      await images.setEdits(image.id, crop(1));
      await images.setEdits(image.id, crop(1));
      await images.undo(image.id);
      expect(await history(), const EditHistory(canUndo: false, canRedo: true));
    });

    test('edits stamp the image but not the project', () async {
      tick();
      await images.setEdits(image.id, crop(1));
      final row = await (db.select(
        db.images,
      )..where((i) => i.id.equals(image.id))).getSingle();
      expect(
        row.updatedAt,
        start.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
      );
      final project = (await projects.watch(projectId).first)!;
      expect(project.updatedAt, isNot(start.add(const Duration(minutes: 1))));
    });

    test('edits changed outside the history are kept for undo', () async {
      await images.setEdits(image.id, crop(1));
      // As a future sync might: change the edits without history.
      await (db.update(db.images)..where((i) => i.id.equals(image.id))).write(
        ImagesCompanion(editsJson: Value(crop(7).toJsonString())),
      );
      await images.setEdits(image.id, crop(2));
      await images.undo(image.id);
      expect(await edits(), crop(7));
      await images.undo(image.id);
      expect(await edits(), crop(1));
    });

    test('deleted or missing images throw', () async {
      await images.delete(image.id);
      await expectLater(
        images.setEdits(image.id, crop(1)),
        throwsA(isA<ImageNotFoundException>()),
      );
      await expectLater(
        images.undo('missing'),
        throwsA(isA<ImageNotFoundException>()),
      );
    });

    test('history updates live', () async {
      final states = <EditHistory>[];
      final sub = images.watchHistory(image.id).listen(states.add);
      await pumpEventQueue();
      await images.setEdits(image.id, crop(1));
      await pumpEventQueue();
      await images.undo(image.id);
      await pumpEventQueue();
      await sub.cancel();
      expect(states, [
        EditHistory.empty,
        const EditHistory(canUndo: true, canRedo: false),
        const EditHistory(canUndo: false, canRedo: true),
      ]);
    });
  });

  group('delete and restore', () {
    test('tombstone keeps the record and the file', () async {
      final image = await importOne('no_exif.jpg');
      tick();
      await images.delete(image.id);

      final row = await db.select(db.images).getSingle();
      final at = start.add(const Duration(minutes: 1)).millisecondsSinceEpoch;
      expect(row.deletedAt, at);
      expect(row.updatedAt, at);
      expect(files.blobFile(image.blobId, 'jpg').existsSync(), isTrue);
    });

    test('repeats are no-ops; unknown ids throw', () async {
      final image = await importOne('no_exif.jpg');
      await images.restore(image.id);
      await images.delete(image.id);
      await images.delete(image.id);
      await expectLater(
        images.delete('missing'),
        throwsA(isA<ImageNotFoundException>()),
      );
      await expectLater(
        images.restore('missing'),
        throwsA(isA<ImageNotFoundException>()),
      );
    });
  });
}
