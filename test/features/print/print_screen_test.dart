// Print setup (m5-design §3): the menu item and ⌘P on the Mac only, size
// modes, Leave out edges, the paper settings, Include, the preview's pages,
// and Save PDF… / Print… with a fake service and PDF build.

import 'dart:async';

import 'package:filbert/app/routes.dart';
import 'package:filbert/features/print/data/print_service.dart';
import 'package:filbert/features/print/data/print_settings_store.dart';
import 'package:filbert/features/print/domain/paper_size.dart';
import 'package:filbert/features/print/domain/print_layout.dart';
import 'package:filbert/features/print/domain/print_settings.dart';
import 'package:filbert/features/print/ui/print_screen.dart';
import 'package:filbert/features/photos/domain/project_image.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:filbert/features/view_aids/domain/view_aids.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_export.dart';
import '../../support/fake_photos.dart';
import '../../support/fake_print.dart';
import '../../support/fake_project_repository.dart';
import '../../support/fixtures.dart';
import '../../support/pump_app.dart';

final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

void main() {
  late FakeProjectRepository projects;
  late FakeImageRepository images;
  late FakePrintSettingsStore store;
  late FakePrintService service;
  late FakePdfBuild build;
  late FakeRenderService exports;
  late String projectId;
  late ProjectImage photo;

  setUp(() {
    projects = FakeProjectRepository();
    images = FakeImageRepository(projects);
    store = FakePrintSettingsStore();
    service = FakePrintService();
    build = FakePdfBuild();
    exports = FakeRenderService();
    projectId = projects.seed('Still life').id;
    // Seeded photos are 40 × 30: 4:3, landscape.
    photo = images.seed(projectId);
  });

  Future<void> pump(WidgetTester tester, {String? location}) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpFilbertApp(
      tester,
      projects: projects,
      images: images,
      renderer: FakeImageRenderer(file: fixtureImage('plain.png')),
      exports: exports,
      initialLocation: location ?? Routes.print(projectId, photo.id),
      overrides: [
        printSettingsStoreProvider.overrideWithValue(store),
        printServiceProvider.overrideWithValue(service),
        printPdfBuildProvider.overrideWithValue(build.call),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> withCanvas(double w, double h) =>
      projects.update(projectId, size: PhysicalSize(w, h, LengthUnit.inches));

  String sizeLine(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('print-size-line'))).data!;

  Future<void> tapIn(WidgetTester tester, String key, String tooltip) async {
    final button = find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byTooltip(tooltip),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// Taps [key]; the render's file is read with real I/O, so this gives it
  /// real time.
  Future<void> tapAndWait(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.tap(button);
    for (var i = 0; i < 300; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (find.text('Preparing pages…').evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  group('opening', () {
    Future<void> openMenu(WidgetTester tester) async {
      if (find.byTooltip('Photo options').hitTestable().evaluate().isEmpty) {
        await tester.tapAt(const Offset(400, 400));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Photo options'));
      await tester.pumpAndSettle();
    }

    testWidgets('Print… is in the photo menu on the Mac', (tester) async {
      await pump(tester, location: Routes.photo(projectId, photo.id));
      await openMenu(tester);
      await tester.tap(find.text('Print…'));
      await tester.pumpAndSettle();
      expect(find.byType(PrintScreen), findsOneWidget);
      expect(find.text('Print setup'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(PrintScreen), findsNothing);
    }, variant: mac);

    testWidgets('⌘P opens it on the Mac', (tester) async {
      await pump(tester, location: Routes.photo(projectId, photo.id));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.byType(PrintScreen), findsOneWidget);
    }, variant: mac);

    testWidgets('Include starts from the aids that are on', (tester) async {
      await pump(tester, location: Routes.photo(projectId, photo.id));
      await tester.tap(find.byKey(const ValueKey('aid-gray')));
      await tester.pumpAndSettle();
      await openMenu(tester);
      await tester.tap(find.text('Print…'));
      await tester.pumpAndSettle();
      final gray = find.byKey(const ValueKey('print-include-tone'));
      expect(gray, findsOneWidget);
      expect(find.byKey(const ValueKey('print-include-grid')), findsNothing);
      expect(tester.widget<CheckboxListTile>(gray).value, isTrue);

      await tester.tap(gray);
      await tester.pumpAndSettle();
      await tapAndWait(tester, find.byKey(const ValueKey('print-save-pdf')));
      expect(exports.requests.last.$2.tone, ToneAid.none);
    }, variant: mac);

    testWidgets('no Print… on a phone', (tester) async {
      await pump(tester, location: Routes.photo(projectId, photo.id));
      await openMenu(tester);
      expect(find.text('Export…'), findsOneWidget);
      expect(find.text('Print…'), findsNothing);
    });
  });

  group('size', () {
    testWidgets('without a physical size: Fit to page, no True size', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('True size'), findsNothing);
      expect(find.text('Leave out edges'), findsNothing);
      final layout = PrintLayout.fitToPage(
        4 / 3,
        PrintSettings.defaults(LengthUnit.inches),
      );
      expect(layout.isTiled, isFalse);
      expect(sizeLine(tester), endsWith('· 1 page'));
      expect(find.byKey(const ValueKey('print-overlap')), findsNothing);
      expect(find.byKey(const ValueKey('print-overview')), findsNothing);
    });

    testWidgets('True size by default with one, tiled on Letter', (
      tester,
    ) async {
      await withCanvas(16, 12);
      await pump(tester);
      expect(find.text('True size'), findsOneWidget);
      final layout = PrintLayout.of(
        pictureWidth: 16,
        pictureHeight: 12,
        settings: PrintSettings.defaults(LengthUnit.inches),
      );
      expect(
        sizeLine(tester),
        'Prints 16 × 12 in · ${layout.tileCount} pages, '
        '${layout.rows} × ${layout.cols}, plus the overview',
      );
      expect(find.byKey(const ValueKey('print-overlap')), findsOneWidget);
      expect(find.byKey(const ValueKey('print-overview')), findsOneWidget);
      expect(
        find.text("Crop to the project's size for an exact fit."),
        findsNothing,
      );
    });

    testWidgets('a canvas of another shape suggests cropping', (tester) async {
      await withCanvas(10, 10);
      await pump(tester);
      expect(
        find.text("Crop to the project's size for an exact fit."),
        findsOneWidget,
      );
    });

    testWidgets('Leave out edges changes what prints; not for Fit to page', (
      tester,
    ) async {
      await withCanvas(8, 6);
      await pump(tester);
      expect(sizeLine(tester), startsWith('Prints 8 × 6 in · '));
      for (final side in ['top', 'bottom', 'left', 'right']) {
        await tapIn(tester, 'print-edge-$side', 'More');
        await tapIn(tester, 'print-edge-$side', 'More');
      }
      expect(
        sizeLine(tester),
        startsWith(
          'Prints 7.5 × 5.5 in of 8 × 6 in '
          '(0.25 in left out on each side) · 1 page',
        ),
      );

      await tapIn(tester, 'print-edge-bottom', 'Less');
      await tapIn(tester, 'print-edge-left', 'Less');
      await tapIn(tester, 'print-edge-left', 'Less');
      await tapIn(tester, 'print-edge-right', 'More');
      expect(
        sizeLine(tester),
        startsWith(
          'Prints 7.63 × 5.63 in of 8 × 6 in '
          '(left out: top 0.25 in, bottom 0.13 in, right 0.38 in) · 1 page',
        ),
      );

      await tester.tap(find.text('Fit to page'));
      await tester.pumpAndSettle();
      expect(find.text('Leave out edges'), findsNothing);
      expect(sizeLine(tester), isNot(contains('left out')));
    });

    testWidgets('custom width and height stay in proportion', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('print-width')), '4');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('print-height')))
            .controller!
            .text,
        '3',
      );
      expect(sizeLine(tester), 'Prints 4 × 3 in · 1 page');

      await tester.enterText(find.byKey(const ValueKey('print-height')), '9');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('print-width')))
            .controller!
            .text,
        '12',
      );
      expect(sizeLine(tester), startsWith('Prints 12 × 9 in · '));
      expect(find.text('Leave out edges'), findsOneWidget);
    });
  });

  group('paper', () {
    testWidgets('changes are remembered', (tester) async {
      await withCanvas(16, 12);
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('print-paper')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A4 (8.27 × 11.69 in)').last);
      await tester.pumpAndSettle();
      expect(store.saved?.paper, PaperSize.a4);

      await tapIn(tester, 'print-margin', 'More');
      expect(store.saved?.margin, 0.625);

      await tester.tap(find.byKey(const ValueKey('print-overview')));
      await tester.pumpAndSettle();
      expect(store.saved?.overview, isFalse);
      expect(sizeLine(tester), isNot(contains('overview')));
    });

    testWidgets('paper sizes show their size in inches', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('print-paper')));
      await tester.pumpAndSettle();
      for (final label in [
        'Letter (8.5 × 11 in)',
        'Legal (8.5 × 14 in)',
        'Tabloid (11 × 17 in)',
        'A4 (8.27 × 11.69 in)',
        'A3 (11.69 × 16.54 in)',
      ]) {
        expect(find.text(label), findsWidgets);
      }
    });

    testWidgets('remembered settings are used', (tester) async {
      store.saved = PrintSettings.defaults(LengthUnit.inches)
          .copyWith(paper: PaperSize.tabloid);
      await pump(tester);
      expect(find.text('Tabloid (11 × 17 in)'), findsOneWidget);
    });
  });

  group('preview', () {
    testWidgets('the overview first, then the pages as assembled', (
      tester,
    ) async {
      await withCanvas(16, 12);
      await pump(tester);
      final layout = PrintLayout.of(
        pictureWidth: 16,
        pictureHeight: 12,
        settings: PrintSettings.defaults(LengthUnit.inches),
      );
      expect(layout.rows, greaterThan(1));
      expect(layout.cols, greaterThan(1));
      Rect at(String label) =>
          tester.getRect(find.byKey(ValueKey('print-sheet-$label')));
      final overview = at('overview');
      final a1 = at('A1'), a2 = at('A2'), b1 = at('B1');
      expect(overview.bottom, lessThan(a1.top));
      expect(a2.left, greaterThan(a1.right));
      expect(a2.top, a1.top);
      expect(b1.top, greaterThan(a1.bottom));
      expect(b1.left, a1.left);
      expect(
        find.text(
          'Print at 100% (Actual size). Check the ruler on the first page.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('one page: no overview, one sheet', (tester) async {
      await pump(tester);
      expect(find.byKey(const ValueKey('print-sheet-overview')), findsNothing);
      expect(find.byKey(const ValueKey('print-sheet-A1')), findsOneWidget);
    });
  });

  group('output', () {
    testWidgets('Save PDF… asks where, builds and saves', (tester) async {
      await withCanvas(16, 12);
      await pump(tester);
      await tapAndWait(tester, find.byKey(const ValueKey('print-save-pdf')));
      expect(service.dialogs, ['Still life print.pdf']);
      expect(build.builds.single.length, greaterThan(1));
      expect(service.saved.single.$2, '/tmp/out.pdf');
      expect(exports.requests.last.$1.id, photo.id);
    });

    testWidgets('a cancelled save dialog builds nothing', (tester) async {
      service.location = null;
      await pump(tester);
      await tapAndWait(tester, find.byKey(const ValueKey('print-save-pdf')));
      expect(service.dialogs, hasLength(1));
      expect(build.builds, isEmpty);
    });

    testWidgets('Cancel while preparing drops the pages', (tester) async {
      build.gate = Completer<void>();
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('print-print')));
      for (var i = 0; i < 300 && build.builds.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(find.text('Preparing pages…'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('print-cancel')));
      await tester.pump();
      expect(find.text('Preparing pages…'), findsNothing);
      expect(find.byKey(const ValueKey('print-print')), findsOneWidget);

      build.gate!.complete();
      await tester.pumpAndSettle();
      expect(service.printed, isEmpty);
      expect(find.text("Couldn't prepare the pages."), findsNothing);
    });

    testWidgets('Print… hands the PDF to the print dialog', (tester) async {
      await pump(tester);
      await tapAndWait(tester, find.byKey(const ValueKey('print-print')));
      expect(service.printed.single.$2, 'Still life print.pdf');
      // A 4:3 photo fits Letter best in landscape.
      expect(service.printed.single.$3, PaperSize.letter.height);
    });

    testWidgets('a failure says so', (tester) async {
      build.failNext = Exception('boom');
      await pump(tester);
      await tapAndWait(tester, find.byKey(const ValueKey('print-save-pdf')));
      expect(find.text("Couldn't prepare the pages."), findsOneWidget);
      expect(service.saved, isEmpty);
    });

    testWidgets('over 100 pages asks first', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('print-width')), '120');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('print-save-pdf')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Save anyway?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(service.dialogs, isEmpty);

      await tester.tap(find.byKey(const ValueKey('print-save-pdf')));
      await tester.pumpAndSettle();
      await tapAndWait(tester, find.widgetWithText(TextButton, 'Save'));
      expect(service.saved, hasLength(1));
    });
  });
}
