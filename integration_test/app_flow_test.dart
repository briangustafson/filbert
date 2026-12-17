// End-to-end flows on an Android emulator (m1-design §8, m2-design §7,
// m3-design §12): M1's photo editing, M2's viewing aids and export, and
// M3's sync between two devices, M4's Ask AI (m4-design §7), M5's
// print setup on the Mac (m5-design §7), M6's Share photos (m6-design
// §6), and M7's project status (m7-design §6).
//
//   flutter test integration_test -d emulator-5554
//   flutter test integration_test -d macos
//
// `flutter test` uninstalls the app afterwards, deleting its data on the
// device: run it on an emulator only.
//
// Everything is real (database, files, rendering, OpenCV detection) except
// the system photo picker, which a test can't drive: a fake hands over a
// generated photo of a canvas. The sync flows also fake Google: sign-in,
// and Drive as an in-memory store both devices share. Ask AI records the
// hand-off's platform calls (share sheet, clipboard) instead of making them. The database is in memory and files go to a
// temp folder, so the test itself never reads or writes the app's own data.
// Both flows are in one file so CI builds the app once.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:exif/exif.dart';
import 'package:drift/native.dart';
import 'package:filbert/app/app.dart';
import 'package:filbert/app/router.dart';
import 'package:filbert/app/routes.dart';
import 'package:filbert/features/ai/data/ai_providers.dart';
import 'package:filbert/features/ai/data/handoff_ai_provider.dart';
import 'package:filbert/features/ai/domain/ai_prompt_composer.dart';
import 'package:filbert/features/ai/domain/builtin_prompts.dart';
import 'package:filbert/features/photo_viewer/photo_files.dart';
import 'package:filbert/core/clock/clock.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/device/device_info.dart';
import 'package:filbert/core/files/file_store.dart';
import 'package:filbert/core/ids/id_generator.dart';
import 'package:filbert/core/settings/app_settings.dart';
import 'package:filbert/features/crop/corners_canvas.dart';
import 'package:filbert/features/crop/crop_screen.dart';
import 'package:filbert/features/photo_viewer/photo_screen.dart';
import 'package:filbert/features/photos/data/image_repository.dart';
import 'package:filbert/features/photos/data/photo_source.dart';
import 'package:filbert/features/photos/domain/project_image.dart';
import 'package:filbert/features/projects/data/project_repository.dart';
import 'package:filbert/features/photo_viewer/photo_page.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:filbert/features/projects/ui/project_list_screen.dart';
import 'package:filbert/features/projects/ui/project_name_field.dart';
import 'package:filbert/features/sync/data/sync_controller.dart';
import 'package:filbert/features/sync/data/sync_providers.dart';
import 'package:filbert/features/sync/data/sync_settings.dart';
import 'package:filbert/core/auth/auth_service.dart';
import 'package:filbert/features/photos/data/photo_imports.dart';
import 'package:filbert/core/imaging/render_geometry.dart';
import 'package:filbert/features/export/data/render_service.dart';
import 'package:filbert/features/print/data/print_service.dart';
import 'package:filbert/features/share/data/photo_sharer.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:sync_engine/testing.dart';
import 'package:filbert/features/view_aids/ui/shaded_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/fake_sync.dart';
import '../test/support/synthetic_canvas.dart';

/// The app with a real, empty in-memory database and files in a temp
/// folder; only the photo picker is faked.
Future<({ProviderContainer container, AppDatabase db, FileStore files})>
_pumpApp(
  WidgetTester tester, {
  bool autoCrop = true,
  List<Override> overrides = const [],
}) async {
  final root = await Directory.systemTemp.createTemp('app_flow');
  addTearDown(() => root.delete(recursive: true));
  const clock = SystemClock();
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  if (!autoCrop) await DriftSettingsStore(db).setAutoCropOnAdd(false);
  final files = LocalFileStore(
    supportDir: Directory('${root.path}/support'),
    cacheDir: Directory('${root.path}/cache'),
  );
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      deviceInfoProvider.overrideWithValue(
        await StoredDeviceInfo.loadOrCreate(db, UuidV7IdGenerator(clock)),
      ),
      fileStoreProvider.overrideWithValue(files),
      photoSourceProvider.overrideWithValue(_SyntheticPhotoSource(root)),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const FilbertApp()),
  );
  return (container: container, db: db, files: files);
}

/// New project: created with a default name, opens its screen. Returns its
/// id.
Future<String> _newProject(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await _tap(tester, find.text('New project'));
  await _pumpUntil(tester, find.text('Add photo'));
  return container
      .read(routerProvider)
      .routeInformationProvider
      .value
      .uri
      .pathSegments
      .last;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('M1: new project → add photo → Crop finds the canvas → apply → '
      'undo → redo → revert', (tester) async {
    final (:container, db: _, files: _) = await _pumpApp(tester);

    _phase('new project');
    final projectId = await _newProject(tester, container);

    _phase('add photo');
    // Add a photo: Crop opens in Corners mode ("Auto-crop photos when
    // added" is on by default) and Find canvas fills in the corners.
    await _tap(tester, find.text('Add photo'));
    await _chooseFromDevice(tester);
    await _pumpUntil(tester, find.byType(CornersCanvas));
    _phase('waiting for detection');
    await _pumpUntil(tester, _enabledButton('Find canvas'));
    expect(
      find.textContaining("Couldn't find the canvas edges"),
      findsNothing,
      reason: 'detection should be confident on the synthetic canvas',
    );

    _phase('apply');
    // Apply: back on the project, the photo has the detected crop.
    await _tap(tester, find.text('Apply'));
    await _pumpUntil(tester, find.text('Add photo'));
    final images = container.read(imageRepositoryProvider);
    Future<ProjectImage> image() async =>
        (await images.watchForProject(projectId).first).single;
    final applied = (await image()).edits.crop;
    expect(applied, isNotNull);
    _expectNear(applied!.quad, SyntheticCanvas.normalizedCorners);

    // Undo, redo, revert from the photo screen's menu.
    _phase('photo screen');
    final imageId = (await image()).id;
    await _tap(tester, find.byKey(ValueKey(imageId)));
    await _pumpUntil(tester, find.byType(PhotoScreen));

    _phase('undo, redo, revert');
    await _menu(tester, 'Undo');
    expect((await image()).edits.crop, isNull, reason: 'undo');
    await _menu(tester, 'Redo');
    expect((await image()).edits.crop, isNotNull, reason: 'redo');
    await _menu(tester, 'Revert to original');
    expect((await image()).edits.crop, isNull, reason: 'revert');

    _phase('back to Crop');
    await _menu(tester, 'Crop/rotate');
    await _pumpUntil(tester, find.byType(CropScreen));

    // Crop/rotate opens in Rectangle mode; Find canvas switches to Corners.
    _phase('find canvas from Crop/rotate');
    await _tap(tester, find.text('Find canvas'));
    await _pumpUntil(tester, find.byType(CornersCanvas));
    await _pumpUntil(tester, _enabledButton('Find canvas'));
    await _tap(tester, find.text('Apply'));
    await _pumpUntil(tester, find.byType(PhotoScreen));
    _expectNear(
      (await image()).edits.crop!.quad,
      SyntheticCanvas.normalizedCorners,
    );
    _phase('done');
  });

  testWidgets('M2: reference + photo → Values and Compare → save as new '
      'image', (tester) async {
    // Auto-crop is the M1 flow's; here photos go straight in.
    final (:container, :db, :files) = await _pumpApp(tester, autoCrop: false);

    _phase('M2 new project');
    final projectId = await _newProject(tester, container);

    _phase('M2 add reference and photo');
    await _tap(tester, find.text('Add reference'));
    await _chooseFromDevice(tester);
    await _pumpUntil(tester, find.text('Add photo'));
    await _tap(tester, find.text('Add photo'));
    await _chooseFromDevice(tester);
    final images = container.read(imageRepositoryProvider);
    Future<List<ProjectImage>> photos() =>
        images.watchForProject(projectId).first;
    await _waitFor(() async => (await photos()).length == 2);
    final project = await container
        .read(projectRepositoryProvider)
        .watch(projectId)
        .first;
    final referenceId = project!.referenceImageId!;
    final progress = (await photos()).firstWhere((p) => p.id != referenceId);

    _phase('M2 photo screen');
    // The grid is lazy; on a wide window (macOS) the larger reference
    // pushes it below the fold, so scroll its tile into being first.
    await tester.scrollUntilVisible(
      find.byKey(ValueKey(progress.id)),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _tap(tester, find.byKey(ValueKey(progress.id)));
    await _pumpUntil(tester, find.byType(PhotoScreen));

    _phase('M2 Values and Compare');
    await _tapAid(tester, 'valueBands');
    await _tapAid(tester, 'compare');
    // The real shader, with the reference's preview blended in.
    await _pumpUntil(
      tester,
      find.byWidgetPredicate(
        (w) =>
            w is ShadedImage &&
            w.params.tone.bands == 5 &&
            w.params.compare?.opacity == 0.5 &&
            w.other != null,
      ),
    );

    _phase('M2 export as new image');
    await _tap(tester, find.byTooltip('Photo options'));
    await _tap(tester, find.text('Export…'));
    await _pumpUntil(tester, find.text('Values (5 bands)'));
    expect(find.text('Compare overlay'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('export-new-photo')));
    await _pumpUntil(
      tester,
      find.byKey(const ValueKey('export-new-photo')),
      gone: true,
      timeout: const Duration(seconds: 60),
    );

    _phase('M2 check the new photo');
    final all = await photos();
    expect(all, hasLength(3));
    final derived = all.firstWhere((p) => p.origin == ImageOrigin.derived);
    final row = await (db.select(
      db.images,
    )..where((t) => t.id.equals(derived.id))).getSingle();
    final from = jsonDecode(row.derivedFromJson!) as Map<String, Object?>;
    expect(from['imageId'], progress.id);
    expect(from['aids'], {
      'tone': 'values',
      'bands': 5,
      'compareImageId': referenceId,
      'opacity': 0.5,
    });
    // Full resolution, with metadata like a camera's (m2-design §3.5).
    expect((derived.width, derived.height), (progress.width, progress.height));
    final bytes = await files.blobFile(derived.blobId, 'jpg').readAsBytes();
    final exif = await readExifFromBytes(bytes);
    expect(exif['Image Software']?.printable, 'Filbert');
    expect(exif['Image Orientation']?.values.firstAsInt(), 1);
    expect(exif['EXIF ExifImageWidth']?.values.firstAsInt(), derived.width);
    expect(exif['EXIF DateTimeOriginal'], isNotNull);
    expect(derived.capturedAt, isNull, reason: 'a derived photo has none');
    // Values on both photos mixed at 50 %: every pixel is a gray.
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final rgba = (await image.toByteData())!.buffer.asUint8List();
    var worst = 0;
    for (var i = 0; i < rgba.length; i += 4) {
      final (r, g, b) = (rgba[i], rgba[i + 1], rgba[i + 2]);
      worst = math.max(worst, math.max((r - g).abs(), (g - b).abs()));
    }
    expect(worst, lessThanOrEqualTo(8), reason: 'JPEG noise only');

    _phase('M2 it is shown');
    await _pumpUntil(
      tester,
      find
          .byWidgetPredicate((w) => w is PhotoPage && w.image.id == derived.id)
          .hitTestable(),
    );
    _phase('M2 done');
  });

  testWidgets('M3: a project made on one device continues on another; an '
      'offline edit on both is resolved through the prompt; nothing is lost', (
    tester,
  ) async {
    // Two devices: two databases, on purpose.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final drive = FakeRemoteStore();
    final mac = await _device('Studio Mac', drive);
    final phone = await _device('Pixel', drive);

    _phase('M3 the Mac: new project, a photo, a name');
    await _show(tester, mac);
    final projectId = await _newProject(tester, mac.container);
    await _tap(tester, find.text('Add photo'));
    await _chooseFromDevice(tester);
    await _waitFor(() async => (await mac.photos(projectId)).length == 1);
    await _tap(tester, find.byType(ProjectNameField));
    await tester.enterText(find.byType(TextField), 'Harbour');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await _waitFor(
      () async => (await mac.project(projectId))?.name == 'Harbour',
    );
    await mac.sync();

    _phase('M3 the phone: the project arrives with its photo');
    await _show(tester, phone);
    await phone.sync();
    await _pumpUntil(tester, find.text('Harbour'));
    await phone.originalsArrive(projectId, 1);
    await _tap(tester, find.text('Harbour'));
    await _pumpUntil(tester, find.text('Add photo'));
    await _pumpUntil(tester, find.byType(Image));

    _phase('M3 both offline: each renames it and adds a photo');
    mac.online = phone.online = false;
    await mac.rename(projectId, 'Harbour at dusk');
    await mac.addPhoto(projectId);
    await tester.pump(const Duration(milliseconds: 50));
    await phone.rename(projectId, 'Harbour, evening'); // the newer
    await phone.addPhoto(projectId);

    _phase('M3 back online: the phone, syncing second, has a conflict');
    mac.online = phone.online = true;
    await mac.sync();
    await phone.sync();
    await _tap(tester, find.byTooltip('Back'));
    await _tap(tester, find.byTooltip('Sync conflicts'));
    await _pumpUntil(tester, find.text('Changed here and on Studio Mac'));
    expect(find.text('This device (Pixel)'), findsOneWidget);
    expect(find.text('Harbour at dusk'), findsOneWidget);

    _phase('M3 keep the phone\'s (newer, preselected)');
    await _tap(tester, find.text('Keep selected'));
    await _pumpUntil(tester, find.text('No conflicts'));
    await phone.sync();
    await mac.sync();

    _phase('M3 both have the kept name and all three photos');
    for (final device in [mac, phone]) {
      expect(
        (await device.project(projectId))?.name,
        'Harbour, evening',
        reason: device.name,
      );
      await device.originalsArrive(projectId, 3);
    }
    _phase('M3 done');
  });

  testWidgets('M4: Ask AI about a photo with the reference; a prompt saved '
      'on the phone is used on the Mac after sync', (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final drive = FakeRemoteStore();
    final phone = await _device('Pixel', drive);
    final mac = await _device('Studio Mac', drive);

    _phase('M4 the phone: a project with a reference and a painting');
    await _show(tester, phone);
    final projectId = await _newProject(tester, phone.container);
    await phone.addPhoto(projectId);
    await phone.addPhoto(projectId);
    final [reference, painting] = await phone.photos(projectId);
    _go(phone, Routes.photo(projectId, reference.id));
    await _menu(tester, 'Set as reference');
    await _waitFor(
      () async =>
          (await phone.project(projectId))?.referenceImageId == reference.id,
    );

    _phase('M4 the phone: Ask AI, edit Check values, save it as my own');
    // Through the project, as a tap would: going from one photo's route to
    // another's keeps the photo screen on its first page.
    _go(phone, Routes.project(projectId));
    await _pumpUntil(tester, find.text('Add photo'));
    _go(phone, Routes.photo(projectId, painting.id));
    await _menu(tester, 'Ask AI…');
    await _tap(tester, find.byKey(const ValueKey('ai-prompt-builtin:values')));
    final includeReference = find.byKey(const ValueKey('ai-include-reference'));
    expect(tester.widget<CheckboxListTile>(includeReference).value, isTrue);
    const edited = 'Are my darks dark enough?';
    expect(builtInPrompts[1].title, 'Check values');
    await tester.enterText(find.byKey(const ValueKey('ai-text')), edited);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('ai-save-prompt')));
    await tester.enterText(
      find.byKey(const ValueKey('ai-prompt-title')),
      'Values check',
    );
    await _tap(tester, find.text('Save'));
    await _pumpUntil(tester, find.text('My prompts'));

    _phase('M4 the phone: Share… hands over both photos and the text');
    await _tap(tester, find.byKey(const ValueKey('ai-send-share')));
    await _pumpUntil(tester, find.text('Ask AI'), gone: true);
    final project = (await phone.project(projectId))!;
    final shared = phone.handoff.shares.single;
    expect(
      shared.text,
      AiPromptComposer.compose(
        text: edited,
        photoIsReference: false,
        withReference: true,
        startNotes: project.startNotes,
        size: project.size,
      ),
    );
    expect(phone.handoff.copied.single, shared.text);
    expect(shared.files.map((f) => f.uri.pathSegments.last), [
      'filbert-1.jpg',
      'filbert-2.jpg',
    ]);
    for (final (i, image) in [painting, reference].indexed) {
      final preview = await phone.container.read(
        previewFileProvider(image).future,
      );
      expect(
        shared.bytes[i],
        await preview.readAsBytes(),
        reason: 'the painting first, then the reference',
      );
    }

    _phase('M4 sync: the prompt reaches the Mac');
    await phone.sync();
    await _show(tester, mac);
    await mac.sync();
    await mac.originalsArrive(projectId, 2);
    _go(mac, Routes.photo(projectId, painting.id));
    await _menu(tester, 'Ask AI…');
    await _tap(tester, find.text('Values check'));
    await _tap(tester, find.byKey(const ValueKey('ai-send-share')));
    await _pumpUntil(tester, find.text('Ask AI'), gone: true);
    expect(
      mac.handoff.shares.single.text,
      startsWith('$edited\n\nThe first image is my painting.'),
    );
    expect(mac.handoff.shares.single.files, hasLength(2));
    _phase('M4 done');
  });

  testWidgets(
    'M5: print a photo at true size across pages; Save PDF writes them',
    (tester) async {
      final out = await Directory.systemTemp.createTemp('print_flow');
      addTearDown(() => out.delete(recursive: true));
      final pdfPath = '${out.path}/print.pdf';
      final suggested = <String>[];
      final (:container, db: _, files: _) = await _pumpApp(
        tester,
        overrides: [
          // The Mac's save dialog can't be driven: it answers a temp file.
          // Everything else is real: the render, the PDF, the write.
          printServiceProvider.overrideWith(
            (ref) => MacPrintService(
              ref.watch(settingsStoreProvider),
              dialog: ({required suggestedName, initialDirectory}) async {
                suggested.add(suggestedName);
                return pdfPath;
              },
            ),
          ),
        ],
      );

      _phase('M5 a 20 × 16 in project with a cropped photo');
      final projectId = await _newProject(tester, container);
      await container
          .read(projectRepositoryProvider)
          .update(
            projectId,
            size: const PhysicalSize(20, 16, LengthUnit.inches),
          );
      await _tap(tester, find.text('Add photo'));
      await _chooseFromDevice(tester);
      await _pumpUntil(tester, find.byType(CornersCanvas));
      await _pumpUntil(tester, _enabledButton('Find canvas'));
      await _tap(tester, find.text('Apply'));
      await _pumpUntil(tester, find.text('Add photo'));
      final photo =
          (await container
                  .read(imageRepositoryProvider)
                  .watchForProject(projectId)
                  .first)
              .single;

      _phase('M5 Print… from the photo screen');
      _go(container, Routes.photo(projectId, photo.id));
      await _pumpUntil(tester, find.byType(PhotoScreen));
      await _menu(tester, 'Print…');
      await _pumpUntil(tester, find.text('Print setup'));
      final sizeLine = find.byKey(const ValueKey('print-size-line'));
      await _pumpUntil(tester, sizeLine);
      final line = tester.widget<Text>(sizeLine).data!;
      debugPrint('APP FLOW: $line');
      // True size on Letter: the photo's long side is the canvas's 20 in,
      // across several pages plus the overview.
      expect(line, startsWith('Prints 20 × '));
      final tiles = int.parse(RegExp(r'(\d+) pages').firstMatch(line)![1]!);
      expect(tiles, greaterThan(1));
      expect(line, endsWith('plus the overview'));

      _phase('M5 Save PDF…');
      await _tap(tester, find.byKey(const ValueKey('print-save-pdf')));
      final file = File(pdfPath);
      await _waitFor(() async => file.existsSync(), timeout: _long);
      await _pumpUntil(tester, find.text('Preparing pages…'), gone: true);
      final name =
          (await container
                  .read(projectRepositoryProvider)
                  .watch(projectId)
                  .first)!
              .name;
      expect(suggested, ['$name print.pdf']);
      final pdf = latin1.decode(file.readAsBytesSync());
      expect(pdf, startsWith('%PDF-'));
      int count(String pattern) => RegExp(pattern).allMatches(pdf).length;
      // Letter, portrait or landscape: one page per tile and the overview,
      // the picture embedded once.
      expect(
        count(r'/MediaBox\s*\[\s*0\s+0\s+(612\s+792|792\s+612)\s*\]'),
        tiles + 1,
      );
      expect(count(r'/Subtype\s*/Image'), 1);
      _phase('M5 done');
    },
    skip: !Platform.isMacOS,
  );

  testWidgets('M6: share two of three photos, in the order ticked; the files '
      'are each photo with its crop at full size', (tester) async {
    final out = await Directory.systemTemp.createTemp('share_flow');
    addTearDown(() => out.delete(recursive: true));
    final shared = <List<File>>[];
    final revealed = <List<String>>[];
    final (:container, db: _, files: _) = await _pumpApp(
      tester,
      overrides: [
        // The share sheet, the folder dialog and Finder can't be driven:
        // they're recorded or answered. Everything else is real: the
        // renders, the named copies, the writes.
        photoSharerProvider.overrideWith(
          (ref) => SystemPhotoSharer(
            ref.watch(settingsStoreProvider),
            exportsDir: ref.watch(fileStoreProvider).exportsDir,
            clock: ref.watch(clockProvider),
            dialog: ({initialDirectory}) async => out.path,
            shareFiles: (files) async => shared.add(files),
            reveal: (paths) async => revealed.add(paths),
          ),
        ),
      ],
    );

    _phase('M6 a project with three photos, the first cropped');
    final projectId = await _newProject(tester, container);
    for (var i = 0; i < 3; i++) {
      await _tap(tester, find.text('Add photo'));
      await _chooseFromDevice(tester);
      await _pumpUntil(tester, find.byType(CornersCanvas));
      await _pumpUntil(tester, _enabledButton('Find canvas'));
      await _tap(tester, find.text(i == 0 ? 'Apply' : 'Skip'));
      await _pumpUntil(tester, find.text('Add photo'));
    }
    final photos = await container
        .read(imageRepositoryProvider)
        .watchForProject(projectId)
        .first;
    expect(photos, hasLength(3));
    final first = photos.firstWhere((p) => !p.edits.isNone);
    final third = photos.lastWhere((p) => p.edits.isNone);
    final name =
        (await container
                .read(projectRepositoryProvider)
                .watch(projectId)
                .first)!
            .name;

    _phase('M6 select two photos and send them');
    final mac = Platform.isMacOS;
    await _tap(tester, find.byTooltip('More'));
    await _tap(
      tester,
      find.text(mac ? 'Save photos to folder…' : 'Share photos…'),
    );
    await _tap(tester, find.byKey(ValueKey('share-tick-${third.id}')));
    await _tap(tester, find.byKey(ValueKey('share-tick-${first.id}')));
    await _pumpUntil(tester, find.text('2 selected'));
    await _tap(tester, find.byKey(const ValueKey('share-send')));
    await _pumpUntil(tester, find.text('Select photos'), gone: true);
    await _pumpUntil(
      tester,
      find.text('2 selected'),
      gone: true,
      timeout: _long,
    );

    _phase('M6 check the files');
    final List<File> sent;
    if (mac) {
      sent = [
        for (final n in [1, 2]) File('${out.path}/$name $n.jpg'),
      ];
      expect(revealed, [
        [for (final f in sent) f.path],
      ]);
    } else {
      sent = shared.single;
    }
    expect(
      [for (final f in sent) f.uri.pathSegments.last],
      ['$name 1.jpg', '$name 2.jpg'],
    );
    for (final (file, photo) in [(sent[0], third), (sent[1], first)]) {
      final size = await _jpegSize(file);
      final expected = RenderPlan.forEdits(
        sourceWidth: photo.width,
        sourceHeight: photo.height,
        edits: photo.edits,
        maxLongEdge: OpenCvRenderService.maxLongEdge,
        maxDecodeLongEdge: OpenCvRenderService.maxLongEdge,
      ).outputSize;
      debugPrint('APP FLOW: ${file.uri.pathSegments.last} $size');
      expect(size, expected);
    }
    expect(
      (await _jpegSize(sent[1])).$1 * (await _jpegSize(sent[1])).$2,
      lessThan(first.width * first.height),
      reason: 'the crop is applied',
    );
    _phase('M6 done');
  });

  testWidgets('M7: status from the chip, a final painting, completing with '
      'the picker; the filter and covers on both devices after sync', (
    tester,
  ) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final drive = FakeRemoteStore();
    final phone = await _device('Pixel', drive);
    final mac = await _device('Studio Mac', drive);

    Future<void> addPhoto() async {
      await _tap(tester, find.text('Add photo'));
      await _chooseFromDevice(tester);
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> setStatus(ProjectStatus status) async {
      await _tap(tester, find.byKey(const ValueKey('status-chip')));
      await _tap(tester, find.byKey(ValueKey('status-${status.name}')));
    }

    // "Back", or "Back (Esc)" on the Mac's photo screen.
    final backButton = find.byWidgetPredicate(
      (w) => w is Tooltip && (w.message?.startsWith('Back') ?? false),
    );
    Future<void> back() async {
      await _pumpUntil(tester, backButton);
      // The photo screen's chrome hides itself after 3 s.
      if (backButton.hitTestable().evaluate().isEmpty) {
        await tester.tapAt(tester.getCenter(find.byType(PageView)));
        await tester.pump(const Duration(milliseconds: 400));
      }
      await _tap(tester, backButton);
    }

    _phase('M7 the phone: a new project is To do');
    await _show(tester, phone);
    final harbour = await _newProject(tester, phone.container);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('status-chip')),
        matching: find.text('To do'),
      ),
      findsOneWidget,
    );
    await phone.rename(harbour, 'Harbour');
    await addPhoto();
    await _waitFor(() async => (await phone.photos(harbour)).length == 1);
    await addPhoto();
    await _waitFor(() async => (await phone.photos(harbour)).length == 2);
    expect((await phone.project(harbour))!.status, ProjectStatus.todo);

    _phase('M7 In progress from the chip');
    await setStatus(ProjectStatus.inProgress);
    await _waitFor(
      () async =>
          (await phone.project(harbour))!.status == ProjectStatus.inProgress,
    );

    _phase('M7 the older photo as the final painting, still In progress');
    final older = (await phone.photos(harbour)).last;
    await _tap(tester, find.byKey(ValueKey(older.id)));
    await _pumpUntil(tester, find.byType(PhotoScreen));
    await _menu(tester, 'Set as final painting');
    await _waitFor(
      () async => (await phone.project(harbour))!.finalImageId == older.id,
    );
    expect((await phone.project(harbour))!.status, ProjectStatus.inProgress);
    await back();
    await _pumpUntil(tester, find.byKey(const ValueKey('final-badge')));

    _phase('M7 a second project, completed with the picker');
    await back();
    final pears = await _newProject(tester, phone.container);
    await phone.rename(pears, 'Pears');
    await addPhoto();
    await _waitFor(() async => (await phone.photos(pears)).length == 1);
    final pearsPhoto = (await phone.photos(pears)).single;
    await setStatus(ProjectStatus.completed);
    await _pumpUntil(tester, find.text('Choose the final painting'));
    await _tap(tester, find.byKey(ValueKey('final-pick-${pearsPhoto.id}')));
    await _waitFor(() async {
      final p = (await phone.project(pears))!;
      return p.status == ProjectStatus.completed &&
          p.finalImageId == pearsPhoto.id;
    });

    _phase('M7 the phone\'s Projects page: filter, check, covers');
    await back();
    await _expectProjectsPage(
      tester,
      all: ['Pears', 'Harbour'],
      todo: [],
      inProgress: ['Harbour'],
      completed: ['Pears'],
      covers: {'Harbour': older.id, 'Pears': pearsPhoto.id},
    );

    _phase('M7 sync; the Mac has both, filter its own (All)');
    await phone.sync();
    await mac.sync();
    final onMac = (await mac.project(pears))!;
    expect(onMac.status, ProjectStatus.completed);
    expect(onMac.finalImageId, pearsPhoto.id);
    expect((await mac.project(harbour))!.finalImageId, older.id);
    await _show(tester, mac);
    await _pumpUntil(tester, find.text('Harbour'));
    await _pumpUntil(tester, find.text('Pears'));
    expect(
      tester.widgetList(find.byType(ProjectCard)),
      hasLength(2),
      reason: "the phone's Completed filter isn't synced",
    );
    await _expectProjectsPage(
      tester,
      all: ['Pears', 'Harbour'],
      todo: [],
      inProgress: ['Harbour'],
      completed: ['Pears'],
      covers: {'Harbour': older.id, 'Pears': pearsPhoto.id},
    );
    _phase('M7 done');
  });
}

/// On the Projects page, starting from All: checks the cards each filter
/// shows (in order), that only completed cards carry the check, and the
/// covers; ends on Completed.
Future<void> _expectProjectsPage(
  WidgetTester tester, {
  required List<String> all,
  required List<String> todo,
  required List<String> inProgress,
  required List<String> completed,
  required Map<String, String> covers,
}) async {
  final filter = find.byKey(const Key('project-filter'));
  await _pumpUntil(tester, filter);
  List<ProjectCard> cards() =>
      tester.widgetList<ProjectCard>(find.byType(ProjectCard)).toList();
  Future<void> expectShown(String label, List<String> names) async {
    await _tap(tester, find.descendant(of: filter, matching: find.text(label)));
    await tester.pump(const Duration(milliseconds: 300));
    expect([for (final c in cards()) c.project.name], names, reason: label);
  }

  await expectShown('All', all);
  for (final card in cards()) {
    expect(
      card.cover?.id,
      covers[card.project.name],
      reason: '${card.project.name} cover',
    );
    expect(
      find.descendant(
        of: find.byWidget(card),
        matching: find.byKey(const Key('completed-mark')),
      ),
      card.project.status == ProjectStatus.completed
          ? findsOneWidget
          : findsNothing,
      reason: '${card.project.name} check',
    );
  }
  await expectShown('To do', todo);
  if (todo.isEmpty) expect(find.text('No projects to do.'), findsOneWidget);
  await expectShown('In progress', inProgress);
  await expectShown('Completed', completed);
}

/// A JPEG's width and height, read from its header.
Future<(int, int)> _jpegSize(File file) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(
    await file.readAsBytes(),
  );
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  final size = (descriptor.width, descriptor.height);
  descriptor.dispose();
  buffer.dispose();
  return size;
}

/// Opens [location] in [device]'s app (a `_Device` or a
/// [ProviderContainer]), as a tap would.
void _go(Object device, String location) => switch (device) {
  final _Device d => d.container,
  final ProviderContainer c => c,
  _ => throw ArgumentError(device),
}.read(routerProvider).go(location);

/// Long enough for a full-size render and PDF build on a slow machine.
const _long = Duration(seconds: 120);

/// What one share sheet was handed; [bytes] read at once, as the other app
/// would.
typedef _Share = ({List<File> files, List<Uint8List> bytes, String text});

/// Records the hand-off's platform calls instead of making them.
class _RecordingHandoff implements AiHandoffPlatform {
  final copied = <String>[];
  final shares = <_Share>[];

  @override
  Future<void> copyText(String text) async => copied.add(text);

  @override
  Future<void> share(List<File> files, String text, {ui.Rect? anchor}) async =>
      shares.add((
        files: files,
        bytes: [for (final f in files) f.readAsBytesSync()],
        text: text,
      ));

  @override
  Future<void> copyFiles(List<File> files) async =>
      fail('Open Claude is not in the flow');

  @override
  Future<String?> chooseFolder({String? initial}) async =>
      fail('Open ChatGPT is not in the flow');

  @override
  Future<void> openUrl(Uri url) async => fail('no browser in the flow');
}

/// Taps the aid toolbar's [name] button, first showing the chrome if it
/// hid itself (after 3 s).
Future<void> _tapAid(WidgetTester tester, String name) async {
  final button = find.byKey(ValueKey('aid-$name'));
  await _pumpUntil(tester, button);
  if (button.hitTestable().evaluate().isEmpty) {
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pump(const Duration(milliseconds: 400));
  }
  await tester.tap(button);
  await tester.pump(const Duration(milliseconds: 400));
}

/// Waits until [done] (checked every 100 ms), pumping frames.
Future<void> _waitFor(
  Future<bool> Function() done, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (!await done()) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Android asks camera or device first; macOS asks files or Google Photos.
Future<void> _chooseFromDevice(WidgetTester tester) async {
  if (Platform.isAndroid) await _tap(tester, find.text('Choose from device'));
  if (Platform.isMacOS) await _tap(tester, find.text('Choose files'));
}

/// Logs progress, so a CI run that hangs shows where.
void _phase(String name) => debugPrint('APP FLOW: $name');

/// Hands over the generated canvas photo, as the picker would: a temp file
/// that import copies and deletes.
class _SyntheticPhotoSource implements PhotoSource {
  _SyntheticPhotoSource(this._dir);

  final Directory _dir;
  var _count = 0;

  @override
  Future<List<PickedPhoto>> pickFromDevice({bool multiple = true}) async => [
    PickedPhoto(
      path: SyntheticCanvas.write('${_dir.path}/picked-${_count++}.jpg').path,
      origin: ImageOrigin.device,
    ),
  ];

  /// As the real source: a camera on Android, none on macOS, so the flow
  /// sees the platform's add-photo path.
  @override
  bool get canTakePhoto => Platform.isAndroid;

  @override
  Future<PickedPhoto?> takePhoto() async => null;

  @override
  Future<List<PickedPhoto>> retrieveLost() async => const [];

  @override
  Future<void> clearLeftovers() async {}
}

/// Pumps frames until [finder] matches; work in isolates and drift streams
/// doesn't keep `pumpAndSettle` busy, so it can return too early.
/// Pumps until [finder] finds something, or with [gone] until it doesn't.
Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  bool gone = false,
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty != gone) {
    if (DateTime.now().isAfter(end)) {
      fail('Timed out waiting for $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _pumpUntil(tester, finder);
  // CI's emulator is small (320 × 640 dp): scroll the target into view.
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

/// Opens the photo screen's menu and picks [item].
Future<void> _menu(WidgetTester tester, String item) async {
  await _tap(tester, find.byTooltip('Photo options'));
  await _tap(tester, find.text(item));
  // Let the edit reach the database.
  await tester.pump(const Duration(milliseconds: 300));
}

/// A button labelled [label] that can be pressed.
Finder _enabledButton(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (w) => w is ButtonStyleButton && w.onPressed != null,
  ),
);

void _expectNear(List<NormPoint> quad, List<(double, double)> truth) {
  for (var i = 0; i < 4; i++) {
    final (x, y) = truth[i];
    expect(
      math.max((quad[i].x - x).abs(), (quad[i].y - y).abs()),
      lessThan(0.01),
      reason: 'corner $i: ${quad[i]} vs ($x, $y)',
    );
  }
}

/// [upper]'s bottom is at or above [lower]'s top: nothing covered.
/// One device in the sync flow: its own database and files, signed in, sync
/// on, reaching [drive] through a network that can be switched off.
class _Device {
  _Device._(
    this.name,
    this.container,
    this.db,
    this.files,
    this._network,
    this.handoff,
  );

  final String name;
  final _RecordingHandoff handoff;
  final ProviderContainer container;
  final AppDatabase db;
  final FileStore files;
  final _Network _network;

  set online(bool value) => _network.online = value;

  Future<Project?> project(String id) =>
      container.read(projectRepositoryProvider).watch(id).first;

  Future<List<ProjectImage>> photos(String projectId) =>
      container.read(imageRepositoryProvider).watchForProject(projectId).first;

  Future<void> rename(String projectId, String name) =>
      container.read(projectRepositoryProvider).update(projectId, name: name);

  Future<void> addPhoto(String projectId) async {
    final before = (await photos(projectId)).length;
    await container
        .read(photoImportsProvider.notifier)
        .pickFromDevice(projectId);
    expect(await photos(projectId), hasLength(before + 1));
  }

  /// Sync now, as Settings does; it must succeed.
  Future<void> sync() async {
    final controller = container.read(syncControllerProvider.notifier);
    await controller.syncNow();
    expect(
      container.read(syncControllerProvider),
      SyncStatus.idle,
      reason: name,
    );
  }

  /// Waits until [projectId] has [count] photos, each original on this
  /// device (other devices' arrive through the downloader).
  Future<void> originalsArrive(String projectId, int count) =>
      _waitFor(() async {
        final all = await photos(projectId);
        if (all.length != count) return false;
        for (final photo in all) {
          if (!await files.blobFile(photo.blobId, 'jpg').exists()) return false;
        }
        return true;
      }, timeout: const Duration(seconds: 60));
}

Future<_Device> _device(String name, FakeRemoteStore drive) async {
  final root = await Directory.systemTemp.createTemp('sync_flow');
  addTearDown(() => root.delete(recursive: true));
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await DriftSettingsStore(db).setAutoCropOnAdd(false);
  final settings = DriftSyncSettingsStore(db);
  await settings.turnOn('painter@example.com');
  await settings.setDeviceName(name);
  final files = LocalFileStore(
    supportDir: Directory('${root.path}/support'),
    cacheDir: Directory('${root.path}/cache'),
  );
  final network = _Network(drive);
  final handoff = _RecordingHandoff();
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      deviceInfoProvider.overrideWithValue(
        await StoredDeviceInfo.loadOrCreate(
          db,
          UuidV7IdGenerator(const SystemClock()),
        ),
      ),
      fileStoreProvider.overrideWithValue(files),
      photoSourceProvider.overrideWithValue(_SyntheticPhotoSource(root)),
      authServiceProvider.overrideWithValue(
        FakeAuthService()..signedIn = const AuthAccount('painter@example.com'),
      ),
      remoteStoreProvider.overrideWithValue(network),
      aiProviderProvider.overrideWithValue(
        HandoffAiProvider(
          files: files,
          clock: const SystemClock(),
          settings: DriftSettingsStore(db),
          platform: handoff,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  // Kept running while the other device is on screen, as on a real one.
  container.listen(syncControllerProvider, (_, _) {});
  return _Device._(name, container, db, files, network, handoff);
}

/// Shows [device]'s app.
Future<void> _show(WidgetTester tester, _Device device) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      key: ValueKey(device.name),
      container: device.container,
      child: const FilbertApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// [drive], or no connection while [online] is false.
class _Network implements RemoteStore {
  _Network(this._drive);

  final FakeRemoteStore _drive;
  var online = true;

  Future<T> _go<T>(Future<T> Function() request) async {
    if (!online) {
      throw const RemoteUnavailable('offline', UnavailableReason.offline);
    }
    return request();
  }

  @override
  Future<RemoteChanges> changes(String? pageToken) =>
      _go(() => _drive.changes(pageToken));

  @override
  Future<List<RemoteFile>> findByName(String name) =>
      _go(() => _drive.findByName(name));

  @override
  Future<({String content, int version})> read(String fileId) =>
      _go(() => _drive.read(fileId));

  @override
  Future<int> version(String fileId) => _go(() => _drive.version(fileId));

  @override
  Future<RemoteFile> create(String name, String content) =>
      _go(() => _drive.create(name, content));

  @override
  Future<RemoteFile> update(String fileId, String content) =>
      _go(() => _drive.update(fileId, content));

  @override
  Future<RemoteFile> upload(String name, Uint8List bytes, String mimeType) =>
      _go(() => _drive.upload(name, bytes, mimeType));

  @override
  Future<Uint8List> download(String fileId) =>
      _go(() => _drive.download(fileId));

  @override
  Future<void> delete(String fileId) => _go(() => _drive.delete(fileId));
}
