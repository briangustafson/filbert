import 'package:filbert/app/router.dart';
import 'package:filbert/app/routes.dart';
import 'package:filbert/core/settings/app_settings.dart';
import 'package:filbert/features/photos/ui/image_thumbnail.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:filbert/features/projects/ui/project_list_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_photos.dart';
import '../../support/fake_project_repository.dart';
import '../../support/fake_settings.dart';
import '../../support/pump_app.dart';

void main() {
  late FakeProjectRepository projects;

  setUp(() => projects = FakeProjectRepository());

  Finder card(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(ProjectCard));

  Future<void> longPressAndDelete(WidgetTester tester, String name) async {
    await tester.longPress(card(name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
  }

  Finder dialogButton(String label) => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(TextButton, label),
  );

  testWidgets('empty state explains how to start', (tester) async {
    await pumpFilbertApp(tester, projects: projects);

    expect(find.text('No projects yet'), findsOneWidget);
    expect(find.text('Tap New project to start one.'), findsOneWidget);
    expect(find.byType(ProjectCard), findsNothing);
    expect(
      find.widgetWithText(FloatingActionButton, 'New project'),
      findsOneWidget,
    );
  });

  testWidgets('shows projects newest first with name and date', (tester) async {
    projects
      ..seed('Old barn', updatedAt: DateTime.utc(2026, 3, 2, 12))
      ..seed('Harbor at dusk', updatedAt: DateTime.utc(2026, 11, 14, 12))
      ..seed('Pears', updatedAt: DateTime.utc(2026, 8, 20, 12));
    await pumpFilbertApp(tester, projects: projects);

    expect(find.text('No projects yet'), findsNothing);
    final names = tester
        .widgetList<ProjectCard>(find.byType(ProjectCard))
        .map((c) => c.project.name);
    expect(names, ['Harbor at dusk', 'Pears', 'Old barn']);
    expect(
      find.descendant(
        of: card('Harbor at dusk'),
        matching: find.text('Nov 14, 2026'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card('Old barn'), matching: find.text('Mar 2, 2026')),
      findsOneWidget,
    );
  });

  testWidgets('list updates when projects change', (tester) async {
    await pumpFilbertApp(tester, projects: projects);
    projects.seed('Arrived later');
    await tester.pumpAndSettle();
    expect(card('Arrived later'), findsOneWidget);
  });

  testWidgets('New project creates one and opens it', (tester) async {
    final container = await pumpFilbertApp(tester, projects: projects);

    await tester.tap(find.text('New project'));
    await tester.pumpAndSettle();

    expect(projects.calls, ['create']);
    final created = projects.live.single;
    expect(
      container.read(routerProvider).state.uri.toString(),
      Routes.project(created.id),
    );
  });

  testWidgets('tapping a card opens the project', (tester) async {
    final p = projects.seed('Pears');
    final container = await pumpFilbertApp(tester, projects: projects);

    await tester.tap(card('Pears'));
    await tester.pumpAndSettle();

    expect(
      container.read(routerProvider).state.uri.toString(),
      Routes.project(p.id),
    );
  });

  testWidgets('long-press → Delete → confirm deletes, with no snackbar', (
    tester,
  ) async {
    final p = projects.seed('Pears');
    projects.seed('Harbor');
    await pumpFilbertApp(tester, projects: projects);

    await longPressAndDelete(tester, 'Pears');
    expect(find.text('Delete “Pears”?'), findsOneWidget);

    await tester.tap(dialogButton('Delete'));
    await tester.pumpAndSettle();

    expect(projects.isDeleted(p.id), isTrue);
    expect(card('Pears'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(projects.calls, ['delete ${p.id}']);
  });

  testWidgets('cancelling the confirm dialog keeps the project', (
    tester,
  ) async {
    projects.seed('Pears');
    await pumpFilbertApp(tester, projects: projects);

    await longPressAndDelete(tester, 'Pears');
    await tester.tap(dialogButton('Cancel'));
    await tester.pumpAndSettle();

    expect(projects.calls, isEmpty);
    expect(card('Pears'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('dismissing the menu does nothing', (tester) async {
    projects.seed('Pears');
    await pumpFilbertApp(tester, projects: projects);

    await tester.longPress(card('Pears'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(projects.calls, isEmpty);
  });

  group('status filter and marks (m7-design §3.4–3.5)', () {
    late FakeSettingsStore settings;

    setUp(() {
      settings = FakeSettingsStore();
      projects
        ..seed('Sketch', updatedAt: DateTime.utc(2026, 11, 3))
        ..seed(
          'Harbor',
          status: ProjectStatus.inProgress,
          updatedAt: DateTime.utc(2026, 11, 2),
        )
        ..seed(
          'Pears',
          status: ProjectStatus.completed,
          updatedAt: DateTime.utc(2026, 11, 1),
        );
    });

    Finder segment(String label) => find.descendant(
      of: find.byKey(const Key('project-filter')),
      matching: find.text(label),
    );

    List<String> shown(WidgetTester tester) => [
      for (final c in tester.widgetList<ProjectCard>(find.byType(ProjectCard)))
        c.project.name,
    ];

    testWidgets('All by default; each status shows only its projects', (
      tester,
    ) async {
      await pumpFilbertApp(tester, projects: projects, settings: settings);
      expect(shown(tester), ['Sketch', 'Harbor', 'Pears']);

      for (final (label, names) in [
        ('To do', ['Sketch']),
        ('In progress', ['Harbor']),
        ('Completed', ['Pears']),
        ('All', ['Sketch', 'Harbor', 'Pears']),
      ]) {
        await tester.tap(segment(label));
        await tester.pumpAndSettle();
        expect(shown(tester), names, reason: label);
      }
      expect(settings.settings.projectFilter, ProjectFilter.all);
    });

    testWidgets('the choice is saved and shown again', (tester) async {
      await pumpFilbertApp(tester, projects: projects, settings: settings);
      await tester.tap(segment('Completed'));
      await tester.pumpAndSettle();
      expect(settings.settings.projectFilter, ProjectFilter.completed);

      await pumpFilbertApp(
        tester,
        projects: projects,
        settings: FakeSettingsStore(
          const AppSettings(projectFilter: ProjectFilter.completed),
        ),
      );
      expect(shown(tester), ['Pears']);
    });

    testWidgets('an empty result says so and keeps New project', (
      tester,
    ) async {
      final only = FakeProjectRepository()..seed('Sketch');
      await pumpFilbertApp(tester, projects: only, settings: settings);

      for (final (label, message) in [
        ('In progress', 'No projects in progress.'),
        ('Completed', 'No completed projects.'),
      ]) {
        await tester.tap(segment(label));
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        expect(find.byType(ProjectCard), findsNothing);
      }
      expect(
        find.widgetWithText(FloatingActionButton, 'New project'),
        findsOneWidget,
      );

      final done = FakeProjectRepository()
        ..seed('Pears', status: ProjectStatus.completed);
      await pumpFilbertApp(
        tester,
        projects: done,
        settings: FakeSettingsStore(
          const AppSettings(projectFilter: ProjectFilter.todo),
        ),
      );
      expect(find.text('No projects to do.'), findsOneWidget);
      expect(find.text('No projects yet'), findsNothing);
    });

    testWidgets('no switch until there is a project', (tester) async {
      await pumpFilbertApp(
        tester,
        projects: FakeProjectRepository(),
        settings: FakeSettingsStore(
          const AppSettings(projectFilter: ProjectFilter.completed),
        ),
      );
      expect(find.byKey(const Key('project-filter')), findsNothing);
      expect(find.text('No projects yet'), findsOneWidget);
    });

    testWidgets('only completed cards carry the check', (tester) async {
      await pumpFilbertApp(tester, projects: projects, settings: settings);
      Finder mark(String name) => find.descendant(
        of: card(name),
        matching: find.byKey(const Key('completed-mark')),
      );
      expect(mark('Pears'), findsOneWidget);
      expect(mark('Sketch'), findsNothing);
      expect(mark('Harbor'), findsNothing);
      expect(find.bySemanticsLabel('Completed'), findsOneWidget);
    });

    testWidgets('a completed card shows its final painting', (tester) async {
      final repo = FakeProjectRepository();
      final p = repo.seed('Pears');
      final images = FakeImageRepository(repo);
      final finalImage = images.seed(p.id);
      images.seed(p.id); // newer
      await repo.setStatus(
        p.id,
        ProjectStatus.completed,
        finalImageId: finalImage.id,
      );
      await pumpFilbertApp(
        tester,
        projects: repo,
        images: images,
        settings: settings,
      );
      final thumb = tester.widget<ImageThumbnail>(
        find.descendant(
          of: card('Pears'),
          matching: find.byType(ImageThumbnail),
        ),
      );
      expect(thumb.image.id, finalImage.id);
      expect(
        find.descendant(
          of: card('Pears'),
          matching: find.byKey(const Key('completed-mark')),
        ),
        findsOneWidget,
      );
    });
  });
}
