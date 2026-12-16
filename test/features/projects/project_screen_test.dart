import 'package:filbert/app/router.dart';
import 'package:filbert/app/routes.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:filbert/features/projects/ui/project_list_screen.dart';
import 'package:filbert/features/projects/ui/proportion_shape.dart';
import 'package:filbert/features/projects/ui/size_picker.dart';
import 'package:filbert/features/projects/ui/start_notes_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_photos.dart';
import '../../support/fake_project_repository.dart';
import '../../support/pump_app.dart';

void main() {
  late FakeProjectRepository projects;
  late Project project;

  setUp(() {
    projects = FakeProjectRepository();
    project = projects.seed('Harbor');
  });

  Future<void> pumpProject(
    WidgetTester tester, {
    LengthUnit unit = LengthUnit.inches,
  }) => pumpFilbertApp(
    tester,
    projects: projects,
    preferredUnit: unit,
    initialLocation: Routes.project(project.id),
  );

  Project current() => projects.live.firstWhere((p) => p.id == project.id);

  group('name', () {
    testWidgets('tap to edit, Enter saves', (tester) async {
      await pumpProject(tester);
      await tester.tap(find.text('Harbor'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Harbor at dusk');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(current().name, 'Harbor at dusk');
      expect(find.text('Harbor at dusk'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('leaving the field saves', (tester) async {
      await pumpProject(tester);
      await tester.tap(find.text('Harbor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Pears');

      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();

      expect(current().name, 'Pears');
    });

    testWidgets('tapping outside saves', (tester) async {
      await pumpProject(tester);
      await tester.tap(find.text('Harbor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Pears');

      await tester.tapAt(const Offset(200, 500));
      await tester.pumpAndSettle();

      expect(current().name, 'Pears');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('a blank name restores the previous one', (tester) async {
      await pumpProject(tester);
      await tester.tap(find.text('Harbor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(projects.calls, isEmpty);
      expect(find.text('Harbor'), findsOneWidget);
    });

    testWidgets('an unchanged name is not saved', (tester) async {
      await pumpProject(tester);
      await tester.tap(find.text('Harbor'));
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(projects.calls, isEmpty);
    });
  });

  group('size', () {
    testWidgets('chip shows the size and opens the picker', (tester) async {
      await pumpProject(tester);
      expect(find.widgetWithText(ActionChip, 'No size'), findsOneWidget);

      await tester.tap(find.widgetWithText(ActionChip, 'No size'));
      await tester.pumpAndSettle();
      expect(find.byType(SizePickerSheet), findsOneWidget);

      await tester.tap(find.text('Size').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '16 × 20'));
      await tester.pumpAndSettle();

      expect(current().size, const PhysicalSize(16, 20, LengthUnit.inches));
      expect(find.widgetWithText(ActionChip, '16 × 20 in'), findsOneWidget);
      final shape = tester.widget<ProportionShape>(
        find.descendant(
          of: find.byType(ActionChip),
          matching: find.byType(ProportionShape),
        ),
      );
      expect((shape.width, shape.height), (16, 20), reason: 'portrait shape');
    });

    testWidgets('picker uses the region unit for new sizes', (tester) async {
      await pumpProject(tester, unit: LengthUnit.centimeters);
      await tester.tap(find.byTooltip('Canvas size'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Size').last);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, '40 × 50'), findsOneWidget);
    });
  });

  group('notes', () {
    testWidgets('collapsed placeholder, expand, and auto-save after typing', (
      tester,
    ) async {
      await pumpProject(tester);
      expect(find.text('Add notes'), findsOneWidget);

      await tester.tap(find.text('Add notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Warm ground');
      await tester.pump(const Duration(milliseconds: 300));
      expect(current().startNotes, '');

      await tester.pump(StartNotesField.saveDelay);
      expect(current().startNotes, 'Warm ground');
      expect(projects.calls, hasLength(1));
    });

    testWidgets('saves immediately when focus leaves, then collapses', (
      tester,
    ) async {
      await pumpProject(tester);
      await tester.tap(find.text('Add notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Limited palette');

      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();

      expect(current().startNotes, 'Limited palette');
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Limited palette'), findsOneWidget);
      expect(projects.calls, hasLength(1));
    });

    testWidgets('tapping outside saves and collapses', (tester) async {
      await pumpProject(tester);
      await tester.tap(find.text('Add notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Thin layers');

      await tester.tapAt(const Offset(200, 500));
      await tester.pumpAndSettle();

      expect(current().startNotes, 'Thin layers');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('saves pending notes when leaving the screen', (tester) async {
      await pumpProject(tester);
      await tester.tap(find.text('Add notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Unfinished thought');

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.byType(ProjectListScreen), findsOneWidget);
      expect(current().startNotes, 'Unfinished thought');
    });
  });

  testWidgets('Delete project → confirm → the list', (tester) async {
    final container = await pumpFilbertApp(
      tester,
      projects: projects,
      initialLocation: Routes.project(project.id),
    );
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete project'));
    await tester.pumpAndSettle();
    expect(find.text('Delete “Harbor”?'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, 'Delete'),
      ),
    );
    await tester.pumpAndSettle();

    expect(projects.isDeleted(project.id), isTrue);
    expect(
      container.read(routerProvider).state.uri.toString(),
      Routes.projectList,
    );
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a missing project shows a way back', (tester) async {
    await pumpFilbertApp(
      tester,
      projects: projects,
      initialLocation: Routes.project('nope'),
    );
    expect(find.text('This project no longer exists.'), findsOneWidget);

    await tester.tap(find.text('Back to projects'));
    await tester.pumpAndSettle();
    expect(find.byType(ProjectListScreen), findsOneWidget);
  });

  group('status (m7-design §3.1)', () {
    late FakeImageRepository images;

    setUp(() => images = FakeImageRepository(projects));

    Future<void> pump(WidgetTester tester) => pumpFilbertApp(
      tester,
      projects: projects,
      images: images,
      initialLocation: Routes.project(project.id),
    );

    Future<void> choose(WidgetTester tester, ProjectStatus status) async {
      await tester.tap(find.byKey(const ValueKey('status-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('status-${status.name}')));
      await tester.pumpAndSettle();
    }

    testWidgets('the chip shows the status beside the size; the menu has '
        'all three, the current one ticked', (tester) async {
      await pump(tester);
      final chip = find.byKey(const ValueKey('status-chip'));
      expect(
        find.descendant(of: chip, matching: find.text('To do')),
        findsOneWidget,
      );
      expect(find.byTooltip('Canvas size'), findsOneWidget);
      expect(find.byTooltip('Status'), findsOneWidget);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      for (final status in ProjectStatus.values) {
        final item = find.byKey(ValueKey('status-${status.name}'));
        expect(item, findsOneWidget);
        expect(
          find.descendant(of: item, matching: find.byIcon(Icons.check)),
          status == ProjectStatus.todo ? findsOneWidget : findsNothing,
        );
      }
    });

    testWidgets('choosing another status changes it', (tester) async {
      await pump(tester);
      await choose(tester, ProjectStatus.inProgress);
      expect(current().status, ProjectStatus.inProgress);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('status-chip')),
          matching: find.text('In progress'),
        ),
        findsOneWidget,
      );
      await choose(tester, ProjectStatus.todo);
      expect(current().status, ProjectStatus.todo);
    });

    testWidgets('Completed with no photos completes at once', (tester) async {
      await pump(tester);
      await choose(tester, ProjectStatus.completed);
      expect(find.text('Choose the final painting'), findsNothing);
      expect(current().status, ProjectStatus.completed);
    });

    testWidgets('Completed with a final painting set: no picker', (
      tester,
    ) async {
      final photo = images.seed(project.id);
      await images.setAsFinal(project.id, photo.id);
      await pump(tester);
      await choose(tester, ProjectStatus.completed);
      expect(find.text('Choose the final painting'), findsNothing);
      expect(current().status, ProjectStatus.completed);
      expect(current().finalImageId, photo.id);
    });

    group('Completed without a final painting asks for one', () {
      testWidgets('picking a photo sets both', (tester) async {
        images.seed(project.id, asReference: true);
        final photo = images.seed(project.id);
        await pump(tester);
        await choose(tester, ProjectStatus.completed);
        expect(find.text('Choose the final painting'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is InkWell && '${w.key}'.contains('final-pick-'),
          ),
          findsNWidgets(2),
          reason: 'the reference is offered too',
        );
        await tester.tap(find.byKey(ValueKey('final-pick-${photo.id}')));
        await tester.pumpAndSettle();
        expect(find.text('Choose the final painting'), findsNothing);
        expect(current().status, ProjectStatus.completed);
        expect(current().finalImageId, photo.id);
        expect(
          projects.calls.last,
          'setStatus ${project.id} completed ${photo.id}',
          reason: 'one write',
        );
      });

      testWidgets('Skip completes with none', (tester) async {
        images.seed(project.id);
        await pump(tester);
        await choose(tester, ProjectStatus.completed);
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
        expect(current().status, ProjectStatus.completed);
        expect(current().finalImageId, isNull);
      });

      testWidgets('Cancel changes nothing', (tester) async {
        images.seed(project.id);
        await pump(tester);
        await choose(tester, ProjectStatus.completed);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(current().status, ProjectStatus.todo);
        expect(projects.calls, isNot(contains(startsWith('setStatus'))));
      });

      testWidgets('a deleted final painting counts as none', (tester) async {
        final gone = images.seed(project.id);
        images.seed(project.id);
        await images.setAsFinal(project.id, gone.id);
        await images.delete(gone.id);
        await pump(tester);
        await choose(tester, ProjectStatus.completed);
        expect(find.text('Choose the final painting'), findsOneWidget);
      });
    });
  });
}
