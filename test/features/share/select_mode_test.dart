import 'dart:async';
import 'dart:io';

import 'package:filbert/app/routes.dart';
import 'package:filbert/core/settings/app_settings.dart';
import 'package:filbert/features/share/data/photo_sharer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_export.dart';
import '../../support/fake_photos.dart';
import '../../support/fake_project_repository.dart';
import '../../support/fake_settings.dart';
import '../../support/fake_share.dart';
import '../../support/pump_app.dart';

final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

void main() {
  late FakeProjectRepository projects;
  late FakeImageRepository images;
  late FakeRenderService exports;
  late FakePhotoSharer sharer;
  late FakeSettingsStore settings;
  late String projectId;

  setUp(() {
    projects = FakeProjectRepository();
    images = FakeImageRepository(projects);
    exports = FakeRenderService();
    sharer = FakePhotoSharer();
    settings = FakeSettingsStore(const AppSettings(autoCropOnAdd: false));
    projectId = projects.seed('Harbor').id;
  });

  Future<void> pumpProject(WidgetTester tester) async {
    // Tall enough for the reference and the grid below it.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpFilbertApp(
      tester,
      projects: projects,
      images: images,
      exports: exports,
      settings: settings,
      initialLocation: Routes.project(projectId),
      overrides: [photoSharerProvider.overrideWithValue(sharer)],
    );
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
  }

  Future<void> startSelecting(WidgetTester tester, String item) async {
    await openMenu(tester);
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  Future<void> tick(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.byKey(ValueKey('share-tick-$id')));
    await tester.tap(find.byKey(ValueKey('share-tick-$id')));
    await tester.pumpAndSettle();
  }

  int? numberOn(WidgetTester tester, String id) {
    final text = find.descendant(
      of: find.byKey(ValueKey('share-tick-$id')),
      matching: find.byType(Text),
    );
    if (text.evaluate().isEmpty) return null;
    return int.parse(tester.widget<Text>(text).data!);
  }

  FilledButton sendButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const ValueKey('share-send')));

  testWidgets('no photos: no Share photos… in the menu', (tester) async {
    await pumpProject(tester);
    await openMenu(tester);
    expect(find.text('Share photos…'), findsNothing);
    expect(find.text('Delete project'), findsOneWidget);
  });

  testWidgets('Android: tick in order, untick renumbers, Share sends the '
      'photos in order with no aids, then select mode ends', (tester) async {
    final ref = images.seed(projectId, asReference: true);
    final a = images.seed(projectId);
    final b = images.seed(projectId);
    await pumpProject(tester);
    await openMenu(tester);
    expect(find.text('Save photos to folder…'), findsNothing);
    await tester.tap(find.text('Share photos…'));
    await tester.pumpAndSettle();

    expect(find.text('Select photos'), findsOneWidget);
    expect(find.text('Add photo'), findsNothing, reason: 'FAB hidden');
    expect(sendButton(tester).onPressed, isNull);
    expect(numberOn(tester, a.id), isNull);

    await tick(tester, b.id);
    await tick(tester, ref.id);
    await tick(tester, a.id);
    expect(find.text('3 selected'), findsOneWidget);
    expect(
      [
        numberOn(tester, b.id),
        numberOn(tester, ref.id),
        numberOn(tester, a.id),
      ],
      [1, 2, 3],
    );

    await tick(tester, b.id);
    expect(find.text('2 selected'), findsOneWidget);
    expect([numberOn(tester, ref.id), numberOn(tester, a.id)], [1, 2]);
    expect(numberOn(tester, b.id), isNull);
    expect(find.text('Harbor'), findsWidgets, reason: 'still on the project');

    await tester.tap(find.byKey(const ValueKey('share-send')));
    await tester.pumpAndSettle();

    expect([for (final r in exports.requests) r.$1.id], [ref.id, a.id]);
    expect(
      exports.requests.every((r) => !r.$2.hasAids),
      isTrue,
      reason: 'no viewing aids',
    );
    expect(sharer.shared.single, hasLength(2));
    expect(sharer.folderDialogs, 0);
    expect(sharer.revealed, isEmpty);
    expect(find.text('Select photos'), findsNothing);
    expect(find.text('Add photo'), findsOneWidget);
  });

  testWidgets('Cancel ends select mode without sending', (tester) async {
    final a = images.seed(projectId);
    await pumpProject(tester);
    await startSelecting(tester, 'Share photos…');
    await tick(tester, a.id);

    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('1 selected'), findsNothing);
    expect(find.byKey(ValueKey('share-tick-${a.id}')), findsNothing);
    expect(exports.requests, isEmpty);
    expect(sharer.shared, isEmpty);
  });

  testWidgets('progress while preparing; ticks, Cancel and Share wait', (
    tester,
  ) async {
    final a = images.seed(projectId);
    final b = images.seed(projectId);
    final c = images.seed(projectId);
    await pumpProject(tester);
    await startSelecting(tester, 'Share photos…');
    await tick(tester, a.id);
    await tick(tester, b.id);

    final first = exports.gate = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('share-send')));
    await tester.pump();
    expect(find.text('Preparing photos… 1 of 2'), findsOneWidget);
    expect(sendButton(tester).onPressed, isNull);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.close))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(ValueKey('share-tick-${c.id}')));
    await tester.pump();
    expect(numberOn(tester, c.id), isNull, reason: 'ticks wait');

    final second = exports.gate = Completer<void>();
    first.complete();
    await tester.pump();
    expect(find.text('Preparing photos… 2 of 2'), findsOneWidget);

    second.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('share-progress')), findsNothing);
    expect(sharer.shared.single, hasLength(2));
    expect(sharer.sharedNames.single, 'Harbor');
    expect(find.text('Select photos'), findsNothing);
  });

  testWidgets('one photo: "Preparing photo…"', (tester) async {
    final a = images.seed(projectId);
    await pumpProject(tester);
    await startSelecting(tester, 'Share photos…');
    await tick(tester, a.id);
    final gate = exports.gate = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('share-send')));
    await tester.pump();
    expect(find.text('Preparing photo…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a photo that fails to prepare is named; nothing is sent; '
      'select mode stays', (tester) async {
    final a = images.seed(projectId);
    final b = images.seed(projectId);
    exports.failAt = 1;
    await pumpProject(tester);
    await startSelecting(tester, 'Share photos…');
    await tick(tester, a.id);
    await tick(tester, b.id);

    await tester.tap(find.byKey(const ValueKey('share-send')));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't prepare photo 2."), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.byKey(const ValueKey('share-progress')), findsNothing);
    expect(sendButton(tester).onPressed, isNotNull, reason: 'can try again');
    expect(sharer.shared, isEmpty);
  });

  testWidgets("a share sheet that won't open says so", (tester) async {
    final a = images.seed(projectId);
    sharer.failNext = StateError('share');
    await pumpProject(tester);
    await startSelecting(tester, 'Share photos…');
    await tick(tester, a.id);

    await tester.tap(find.byKey(const ValueKey('share-send')));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't open the share sheet."), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('a photo deleted while ticked drops out', (tester) async {
    final a = images.seed(projectId);
    final b = images.seed(projectId);
    await pumpProject(tester);
    await startSelecting(tester, 'Share photos…');
    await tick(tester, a.id);
    await tick(tester, b.id);

    await images.delete(a.id);
    await tester.pumpAndSettle();

    expect(find.text('1 selected'), findsOneWidget);
    expect(numberOn(tester, b.id), 1);
  });

  testWidgets('list view: ticks at the row start; swiping does not delete', (
    tester,
  ) async {
    settings = FakeSettingsStore(
      const AppSettings(autoCropOnAdd: false, photosAsList: true),
    );
    final a = images.seed(projectId, capturedAt: DateTime(2026, 1, 5, 17, 13));
    await pumpProject(tester);
    await startSelecting(tester, 'Share photos…');

    await tester.fling(
      find.text('Jan 5, 2026 5:13 PM'),
      const Offset(-600, 0),
      2000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete this photo?'), findsNothing);

    await tester.tap(find.text('Jan 5, 2026 5:13 PM'));
    await tester.pumpAndSettle();
    expect(numberOn(tester, a.id), 1);
    expect(find.text('1 selected'), findsOneWidget);
  });

  group('Mac', () {
    testWidgets('Save… asks for the folder first, then saves in order', (
      tester,
    ) async {
      final a = images.seed(projectId);
      final b = images.seed(projectId);
      await pumpProject(tester);
      await openMenu(tester);
      expect(find.text('Share photos…'), findsNothing);
      await tester.tap(find.text('Save photos to folder…'));
      await tester.pumpAndSettle();
      await tick(tester, b.id);
      await tick(tester, a.id);

      sharer.folderToChoose = null;
      await tester.tap(find.text('Save…'));
      await tester.pumpAndSettle();
      expect(sharer.folderDialogs, 1);
      expect(exports.requests, isEmpty, reason: 'cancelled: nothing renders');
      expect(find.text('2 selected'), findsOneWidget);

      sharer.folderToChoose = '/Users/me/Out';
      await tester.tap(find.text('Save…'));
      await tester.pumpAndSettle();
      expect([for (final r in exports.requests) r.$1.id], [b.id, a.id]);
      final saved = sharer.saved.single;
      expect(saved.folder, '/Users/me/Out');
      expect(saved.projectName, 'Harbor');
      expect(saved.files, hasLength(2));
      expect(sharer.revealed, [
        ['/Users/me/Out/Harbor 1.jpg', '/Users/me/Out/Harbor 2.jpg'],
      ], reason: 'shown in Finder, selected');
      expect(find.text('Select photos'), findsNothing);
    }, variant: mac);

    testWidgets("a write that fails says so; select mode stays", (
      tester,
    ) async {
      final a = images.seed(projectId);
      sharer.failNext = const FileSystemException('full');
      await pumpProject(tester);
      await startSelecting(tester, 'Save photos to folder…');
      await tick(tester, a.id);

      await tester.tap(find.text('Save…'));
      await tester.pumpAndSettle();

      expect(find.text("Couldn't save the photos."), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      expect(sharer.revealed, isEmpty);
    }, variant: mac);

    testWidgets('Escape leaves select mode before leaving the project', (
      tester,
    ) async {
      images.seed(projectId);
      await pumpProject(tester);
      await startSelecting(tester, 'Save photos to folder…');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Select photos'), findsNothing);
      expect(find.byTooltip('More'), findsOneWidget, reason: 'still here');
    }, variant: mac);

    testWidgets('the Delete key does not delete while selecting', (
      tester,
    ) async {
      final a = images.seed(projectId);
      await pumpProject(tester);
      await startSelecting(tester, 'Save photos to folder…');
      // The tile's InkWell's own focus node, from inside its Focus.
      final focus = tester.element(
        find
            .descendant(
              of: find.descendant(
                of: find.byKey(ValueKey(a.id)),
                matching: find.byType(InkWell),
              ),
              matching: find.byType(Focus),
            )
            .first,
      );
      Element? inside;
      focus.visitChildren((c) => inside = c);
      Focus.of(inside!, createDependency: false).requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('Delete this photo?'), findsNothing);
      expect(images.isDeleted(a.id), isFalse);
    }, variant: mac);
  });
}
