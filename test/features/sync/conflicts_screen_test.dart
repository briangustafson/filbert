// The sync-conflicts badge and screen (m3-design §7.2).
import 'package:filbert/app/routes.dart';
import 'package:filbert/core/clock/clock.dart';
import 'package:filbert/features/photos/domain/project_image.dart';
import 'package:filbert/features/sync/data/conflicts.dart';
import 'package:filbert/features/sync/data/sync_settings.dart';
import 'package:filbert/features/sync/ui/conflicts_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sync_engine/sync_engine.dart';

import '../../support/fake_photos.dart';
import '../../support/fake_project_repository.dart';
import '../../support/fake_sync.dart';
import '../../support/fixtures.dart';
import '../../support/pump_app.dart';

final _now = DateTime.utc(2026, 11, 25, 12);

ConflictVersion _version(Duration ago, {String? name, bool deleted = false}) =>
    ConflictVersion(
      deviceName: name,
      changedAt: _now.subtract(ago),
      deleted: deleted,
    );

ProjectImage _photo(String id, {Edits edits = Edits.none}) => ProjectImage(
  id: id,
  projectId: 'p1',
  blobId: 'b-$id',
  mimeType: 'image/jpeg',
  width: 400,
  height: 300,
  origin: ImageOrigin.camera,
  capturedAt: null,
  edits: edits,
  createdAt: _now,
  updatedAt: _now,
  updatedByDeviceId: 'd',
);

SyncConflictView _projectConflict({
  Duration hereAgo = const Duration(hours: 3),
  Duration thereAgo = const Duration(minutes: 5),
  String? thereName = 'Pixel 11',
}) => SyncConflictView(
  key: (kind: RecordKind.project, id: 'p1'),
  title: 'Harbour at dusk',
  here: _version(hereAgo, name: 'Studio Mac'),
  there: _version(thereAgo, name: thereName),
  detail: const ProjectConflictDetail(
    fields: [
      (label: 'Name', here: 'Harbour at dusk', there: 'Harbour, evening'),
      (label: 'Size', here: '16 × 20 in', there: '18 × 24 in'),
    ],
    referenceChanged: false,
  ),
);

SyncConflictView _imageConflict({bool thereDeleted = false}) =>
    SyncConflictView(
      key: (kind: RecordKind.image, id: 'i1'),
      title: 'Harbour at dusk',
      here: _version(const Duration(minutes: 1), name: 'Studio Mac'),
      there: _version(
        const Duration(hours: 2),
        name: 'Pixel 11',
        deleted: thereDeleted,
      ),
      detail: ImageConflictDetail(
        here: _photo('i1'),
        there: _photo('i1', edits: const Edits(quarterTurns: 1)),
      ),
    );

void main() {
  late FakeConflictRepository conflicts;
  late FakeImageRenderer renderer;

  Future<void> pump(WidgetTester tester, {String? location}) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final projects = FakeProjectRepository();
    await pumpFilbertApp(
      tester,
      projects: projects,
      images: FakeImageRepository(projects),
      renderer: renderer,
      conflicts: conflicts,
      syncSettings: FakeSyncSettingsStore(
        const SyncSettings(enabled: true, account: 'painter@example.com'),
      ),
      initialLocation: location,
      overrides: [clockProvider.overrideWithValue(FakeClock(_now))],
    );
  }

  setUp(() => renderer = FakeImageRenderer(file: fixtureImage('no_exif.jpg')));

  testWidgets('no conflicts: no badge', (tester) async {
    conflicts = FakeConflictRepository();
    await pump(tester);
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('the badge counts the conflicts and opens them', (tester) async {
    conflicts = FakeConflictRepository([_projectConflict(), _imageConflict()]);
    await pump(tester);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byTooltip('Sync conflicts'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ConflictsScreen), findsOneWidget);
  });

  testWidgets('a project card shows the fields that differ, newest chosen', (
    tester,
  ) async {
    conflicts = FakeConflictRepository([_projectConflict()]);
    await pump(tester, location: Routes.conflicts);

    expect(find.text('Changed here and on Pixel 11'), findsOneWidget);
    expect(find.text('This device (Studio Mac)'), findsOneWidget);
    expect(find.text('Changed 3 hours ago'), findsOneWidget);
    expect(find.text('Changed 5 minutes ago'), findsOneWidget);
    expect(find.text('Harbour, evening'), findsOneWidget);
    expect(find.text('18 × 24 in'), findsOneWidget);

    // Pixel 11's is newer, so it's chosen.
    await tester.tap(find.text('Keep selected'));
    await tester.pump();
    expect(conflicts.resolved, ['p1 keepThere']);
  });

  testWidgets('a project card shows the status and the final painting', (
    tester,
  ) async {
    conflicts = FakeConflictRepository([
      SyncConflictView(
        key: (kind: RecordKind.project, id: 'p1'),
        title: 'Harbour at dusk',
        here: _version(const Duration(hours: 3), name: 'Studio Mac'),
        there: _version(const Duration(minutes: 5), name: 'Pixel 11'),
        detail: ProjectConflictDetail(
          fields: const [
            (label: 'Status', here: 'In progress', there: 'Completed'),
          ],
          referenceChanged: false,
          finalChanged: true,
          thereFinal: _photo('i2'),
        ),
      ),
    ]);
    await pump(tester, location: Routes.conflicts);
    expect(find.text('Status'), findsNWidgets(2));
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Final painting'), findsNWidgets(2));
    expect(find.text('None'), findsOneWidget, reason: 'none here');
    expect(
      renderer.requests.where((r) => r.startsWith('thumbnail i2')),
      hasLength(1),
    );
  });

  testWidgets('choosing this device\'s version keeps it', (tester) async {
    conflicts = FakeConflictRepository([_projectConflict()]);
    await pump(tester, location: Routes.conflicts);
    await tester.tap(find.text('This device (Studio Mac)'));
    await tester.pump();
    await tester.tap(find.text('Keep selected'));
    await tester.pump();
    expect(conflicts.resolved, ['p1 keepHere']);
    expect(find.text('No conflicts'), findsOneWidget);
  });

  testWidgets('a version pushed without a name is from "another device"', (
    tester,
  ) async {
    conflicts = FakeConflictRepository([_projectConflict(thereName: null)]);
    await pump(tester, location: Routes.conflicts);
    expect(find.text('Changed here and on another device'), findsOneWidget);
    expect(find.text('Another device'), findsOneWidget);
  });

  testWidgets('a photo card renders both crops', (tester) async {
    conflicts = FakeConflictRepository([_imageConflict()]);
    await pump(tester, location: Routes.conflicts);
    expect(find.text('A photo in Harbour at dusk'), findsOneWidget);
    expect(
      renderer.requests.where((r) => r.startsWith('thumbnail i1')),
      hasLength(2),
    );
    // This device's is newer here.
    await tester.tap(find.text('Keep selected'));
    await tester.pump();
    expect(conflicts.resolved, ['i1 keepHere']);
  });

  testWidgets('a deleted version says so', (tester) async {
    conflicts = FakeConflictRepository([_imageConflict(thereDeleted: true)]);
    await pump(tester, location: Routes.conflicts);
    expect(find.text('Deleted 2 hours ago'), findsOneWidget);
    expect(find.text('Deleted'), findsOneWidget);
  });
}
