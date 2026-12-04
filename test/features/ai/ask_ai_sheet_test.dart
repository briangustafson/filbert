// The Ask AI sheet (m4-design §3): prompts, the text box, include options,
// own prompts, and what the provider receives. The provider and the prompt
// repository are fakes.

import 'dart:io';

import 'package:filbert/app/routes.dart';
import 'package:filbert/features/ai/domain/ai_prompt_composer.dart';
import 'package:filbert/features/ai/domain/ai_provider.dart';
import 'package:filbert/features/ai/domain/builtin_prompts.dart';
import 'package:filbert/features/photos/domain/project_image.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_ai.dart';
import '../../support/fake_photos.dart';
import '../../support/fake_project_repository.dart';
import '../../support/fixtures.dart';
import '../../support/pump_app.dart';

void main() {
  late FakeProjectRepository projects;
  late FakeImageRepository images;
  late FakeImageRenderer renderer;
  late FakePromptRepository prompts;
  late String projectId;

  const critique = 'builtin:critique';
  const values = 'builtin:values';

  setUp(() {
    projects = FakeProjectRepository();
    images = FakeImageRepository(projects);
    renderer = FakeImageRenderer(file: fixtureImage('plain.png'));
    prompts = FakePromptRepository();
    projectId = projects.seed('Harbour').id;
  });

  Future<void> describe({String notes = '', ProjectSize? size}) =>
      projects.update(projectId, startNotes: notes, size: size);

  for (final desktop in [false, true]) {
    group(desktop ? 'desktop' : 'phone', () {
      late FakeAiProvider ai;

      setUp(
        () => ai = FakeAiProvider(
          targets: desktop
              ? const [AiTarget.share, AiTarget.claude, AiTarget.chatGpt]
              : const [AiTarget.share],
        ),
      );

      Future<void> open(WidgetTester tester, ProjectImage photo) async {
        tester.view.physicalSize = desktop
            ? const Size(1280, 900)
            : const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpFilbertApp(
          tester,
          projects: projects,
          images: images,
          renderer: renderer,
          prompts: prompts,
          ai: ai,
          initialLocation: Routes.photo(projectId, photo.id),
        );
        if (find.byTooltip('Photo options').hitTestable().evaluate().isEmpty) {
          await tester.tapAt(const Offset(200, 300));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Photo options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ask AI…'));
        await tester.pumpAndSettle();
      }

      Future<void> tap(WidgetTester tester, Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Finder prompt(String id) => find.byKey(ValueKey('ai-prompt-$id'));
      Finder include(String what) => find.byKey(ValueKey('ai-include-$what'));
      final textBox = find.byKey(const ValueKey('ai-text'));
      final share = find.byKey(const ValueKey('ai-send-share'));
      String boxText(WidgetTester tester) =>
          tester.widget<TextField>(textBox).controller!.text;

      testWidgets('defaults: the first built-in, everything included', (
        tester,
      ) async {
        await describe(
          notes: 'Warm ground',
          size: const PhysicalSize(16, 20, LengthUnit.inches),
        );
        final reference = images.seed(projectId, asReference: true);
        final photo = images.seed(projectId);
        final dir = Directory.systemTemp.createTempSync('ask_ai');
        addTearDown(() => dir.deleteSync(recursive: true));
        final previews = {
          for (final (id, name) in [
            (photo.id, 'photo.png'),
            (reference.id, 'reference.png'),
          ])
            id: fixtureImage('plain.png').copySync('${dir.path}/$name'),
        };
        renderer = FakeImageRenderer(
          file: fixtureImage('plain.png'),
          previews: previews,
        );
        await open(tester, photo);

        expect(find.text('Ask AI'), findsOneWidget);
        expect(tester.widget<ListTile>(prompt(critique)).selected, isTrue);
        expect(boxText(tester), builtInPrompts.first.text);
        for (final what in ['reference', 'notes', 'size']) {
          expect(tester.widget<CheckboxListTile>(include(what)).value, isTrue);
        }
        expect(find.text('Size (16 × 20 in)'), findsOneWidget);
        expect(find.text('Save as my prompt'), findsNothing);
        expect(
          find.byKey(const ValueKey('ai-send-claude')),
          desktop ? findsOneWidget : findsNothing,
        );

        await tap(tester, share);
        final (request, target) = ai.sent.single;
        expect(target, AiTarget.share);
        expect(
          request.text,
          AiPromptComposer.compose(
            text: builtInPrompts.first.text,
            photoIsReference: false,
            withReference: true,
            startNotes: 'Warm ground',
            size: const PhysicalSize(16, 20, LengthUnit.inches),
          ),
        );
        expect(request.images.map((f) => f.path), [
          previews[photo.id]!.path,
          previews[reference.id]!.path,
        ], reason: 'the painting first, then the reference');
        expect(find.text('Ask AI'), findsNothing, reason: 'sheet closed');
        expect(tester.takeException(), isNull);
      });

      testWidgets('nothing to include: no Include section, one image', (
        tester,
      ) async {
        final photo = images.seed(projectId);
        await open(tester, photo);
        expect(find.text('Include'), findsNothing);
        await tap(tester, share);
        final request = ai.sent.single.$1;
        expect(request.images, hasLength(1));
        expect(request.text, endsWith('\n\nThe image is my painting.'));
      });

      testWidgets('asking about the reference itself', (tester) async {
        final reference = images.seed(projectId, asReference: true);
        images.seed(projectId);
        await open(tester, reference);
        expect(include('reference'), findsNothing);
        await tap(tester, share);
        final request = ai.sent.single.$1;
        expect(request.images, hasLength(1));
        expect(request.text, endsWith('The image is my reference photo.'));
      });

      testWidgets('unchecked options are left out; the compare hint', (
        tester,
      ) async {
        await describe(notes: 'Warm ground');
        images.seed(projectId, asReference: true);
        final photo = images.seed(projectId);
        await open(tester, photo);
        const hint = 'This prompt compares with the reference.';

        await tap(tester, prompt(values));
        expect(boxText(tester), builtInPrompts[1].text);
        expect(find.text(hint), findsNothing, reason: 'reference included');
        await tap(tester, include('reference'));
        expect(find.text(hint), findsOneWidget);
        await tap(tester, include('notes'));
        await tap(tester, share);
        final request = ai.sent.single.$1;
        expect(request.images, hasLength(1));
        expect(request.text, isNot(contains('Warm ground')));
        expect(request.text, startsWith(builtInPrompts[1].text));
      });

      testWidgets('edited text is sent; Save as my prompt keeps it', (
        tester,
      ) async {
        final photo = images.seed(projectId);
        await open(tester, photo);

        await tester.enterText(textBox, 'Is the sky too blue?');
        await tester.pumpAndSettle();
        await tap(tester, find.byKey(const ValueKey('ai-save-prompt')));
        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('ai-prompt-title')))
              .controller!
              .text,
          'Critique my painting',
          reason: 'prefilled from the selected prompt',
        );
        await tester.enterText(
          find.byKey(const ValueKey('ai-prompt-title')),
          'Sky',
        );
        await tap(tester, find.text('Save'));

        final saved = prompts.all.single;
        expect((saved.title, saved.text), ('Sky', 'Is the sky too blue?'));
        expect(find.text('My prompts'), findsOneWidget);
        expect(tester.widget<ListTile>(prompt(saved.id)).selected, isTrue);
        expect(find.text('Save as my prompt'), findsNothing);

        await tap(tester, share);
        expect(ai.sent.single.$1.text, startsWith('Is the sky too blue?\n\n'));
      });

      testWidgets('switching prompts replaces edits', (tester) async {
        final photo = images.seed(projectId);
        await open(tester, photo);
        await tester.enterText(textBox, 'Something else');
        await tester.pumpAndSettle();
        await tap(tester, prompt(values));
        expect(boxText(tester), builtInPrompts[1].text);
      });

      testWidgets('own prompts: listed by title, edited, deleted', (
        tester,
      ) async {
        final edges = prompts.seed('edges', 'Are my edges too hard?');
        prompts.seed('Atmosphere', 'Does it feel airy?');
        final photo = images.seed(projectId);
        await open(tester, photo);

        final titles = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((t) => (t.title! as Text).data)
            .toList();
        expect(titles.sublist(titles.length - 2), ['Atmosphere', 'edges']);
        expect(
          find.byKey(const ValueKey('ai-edit-builtin:critique')),
          findsNothing,
        );

        await tap(tester, prompt(edges.id));
        expect(boxText(tester), 'Are my edges too hard?');
        await tap(tester, find.byKey(ValueKey('ai-edit-${edges.id}')));
        await tester.enterText(
          find.byKey(const ValueKey('ai-edit-text')),
          'Are my edges too soft?',
        );
        await tap(tester, find.byKey(const ValueKey('ai-edit-save')));
        expect(prompts.all.last.text, 'Are my edges too soft?');
        expect(boxText(tester), 'Are my edges too soft?', reason: 'selected');

        await tap(tester, find.byKey(ValueKey('ai-edit-${edges.id}')));
        await tap(tester, find.byKey(const ValueKey('ai-edit-delete')));
        expect(find.text('Delete this prompt?'), findsOneWidget);
        await tap(tester, find.widgetWithText(TextButton, 'Delete').last);
        expect(prompts.all.map((p) => p.title), ['Atmosphere']);
        expect(prompt(edges.id), findsNothing);
        expect(tester.widget<ListTile>(prompt(critique)).selected, isTrue);
        expect(boxText(tester), builtInPrompts.first.text);
      });

      testWidgets('a failed hand-off shows in the sheet', (tester) async {
        final photo = images.seed(projectId);
        await open(tester, photo);
        ai.fail = true;
        await tap(tester, share);
        expect(find.text("Couldn't hand this off."), findsOneWidget);
        expect(find.text('Ask AI'), findsOneWidget, reason: 'still open');
        await tap(tester, share);
        expect(ai.sent, hasLength(1));
        expect(tester.takeException(), isNull);
      });

      testWidgets("the button's rect goes with the send", (tester) async {
        final photo = images.seed(projectId);
        await open(tester, photo);
        await tester.ensureVisible(share);
        await tester.pumpAndSettle();
        final rect = tester.getRect(share);
        await tester.tap(share);
        await tester.pumpAndSettle();
        expect(ai.anchors.single, rect);
      });

      testWidgets('a cancelled hand-off keeps the sheet open', (tester) async {
        final photo = images.seed(projectId);
        await open(tester, photo);
        ai.cancel = true;
        await tap(tester, share);
        expect(find.text('Ask AI'), findsOneWidget, reason: 'still open');
        expect(find.text("Couldn't hand this off."), findsNothing);
        expect(tester.widget<FilledButton>(share).onPressed, isNotNull);
        await tap(tester, share);
        expect(ai.sent, hasLength(1));
      });

      if (desktop) {
        testWidgets('Open Claude and Open ChatGPT send to their target', (
          tester,
        ) async {
          final photo = images.seed(projectId);
          await open(tester, photo);
          await tap(tester, find.byKey(const ValueKey('ai-send-claude')));
          expect(ai.sent.single.$2, AiTarget.claude);
          await tester.tap(find.byTooltip('Photo options'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Ask AI…'));
          await tester.pumpAndSettle();
          await tap(tester, find.byKey(const ValueKey('ai-send-chatGpt')));
          expect(ai.sent.last.$2, AiTarget.chatGpt);
        });
      }
    });
  }
}
