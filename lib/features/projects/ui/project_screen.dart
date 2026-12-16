import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/layout.dart';
import '../../../app/routes.dart';
import '../../../app/shortcuts.dart';
import '../../../core/units/unit_preference.dart';
import '../../photos/data/image_providers.dart';
import '../../photos/ui/add_photos.dart';
import '../../photos/ui/photo_drop.dart';
import '../../photos/ui/project_photos.dart';
import '../../share/ui/select_mode.dart';
import '../../share/ui/send_photos.dart';
import '../data/project_providers.dart';
import '../data/project_repository.dart';
import '../../photos/domain/project_image.dart';
import '../domain/project.dart';
import '../domain/size_presets.dart';
import 'delete_project.dart';
import 'project_name_field.dart';
import 'proportion_shape.dart';
import 'size_picker.dart';
import 'start_notes_field.dart';
import 'status_chip.dart';

/// A project: header (name, size, notes), reference slot, and photo
/// grid (m1-design §3.3).
class ProjectScreen extends ConsumerWidget {
  const ProjectScreen({super.key, required this.projectId});

  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider(projectId));
    return switch (project) {
      AsyncData(value: final Project p) => _ProjectView(project: p),
      AsyncData() => const _MissingProject(),
      AsyncError() => const _MissingProject(),
      _ => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

class _ProjectView extends ConsumerStatefulWidget {
  const _ProjectView({required this.project});

  final Project project;

  @override
  ConsumerState<_ProjectView> createState() => _ProjectViewState();
}

class _ProjectViewState extends ConsumerState<_ProjectView> {
  /// The empty reference slot: a drop there sets the reference.
  final _referenceSlot = GlobalKey();

  bool _overReferenceSlot(Offset globalPosition) {
    final box = _referenceSlot.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return false;
    return (box.localToGlobal(Offset.zero) & box.size).contains(globalPosition);
  }

  /// Select mode's app bar (m6-design §3.1): close, the count, and the
  /// action, disabled while nothing is ticked. While the photos are being
  /// prepared ([progress]) it shows how far it has got, and close and the
  /// action are disabled.
  PreferredSizeWidget _selectBar(
    Project project,
    List<String> ticked,
    List<ProjectImage> images,
    ShareKind kind,
    SendProgress? progress,
  ) {
    final busy = progress != null;
    final byId = {for (final i in images) i.id: i};
    final photos = [for (final id in ticked) ?byId[id]];
    return AppBar(
      leading: IconButton(
        tooltip: 'Cancel',
        icon: const Icon(Icons.close),
        onPressed: busy
            ? null
            : ref.read(shareSelectModeProvider(project.id).notifier).end,
      ),
      title: Text(
        photos.isEmpty ? 'Select photos' : '${photos.length} selected',
      ),
      actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: FilledButton(
            key: const ValueKey('share-send'),
            onPressed: photos.isEmpty || busy
                ? null
                : () => sendPhotos(context, ref, project, photos, kind),
            child: Text(kind.actionLabel),
          ),
        ),
      ],
      bottom: progress == null ? null : SendProgressBar(progress: progress),
    );
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final repository = ref.watch(projectRepositoryProvider);
    final selection = ref.watch(shareSelectModeProvider(project.id));
    final progress = ref.watch(photoSendProgressProvider(project.id));
    final selectMode = ref.read(shareSelectModeProvider(project.id).notifier);
    final images = ref.watch(projectImagesProvider(project.id)).value ?? [];
    final shareKind = ShareKind.current;
    return PhotoDropTarget(
      hint: (at) => _overReferenceSlot(at)
          ? 'Drop to set the reference'
          : 'Drop to add photos',
      onDrop: (photos, at) => addDroppedPhotos(
        context,
        ref,
        project.id,
        photos,
        asReference: _overReferenceSlot(at),
      ),
      child: KeyBindings(
        bindings: [
          KeyBinding(
            command(LogicalKeyboardKey.keyO),
            () => addPhotos(context, ref, project.id),
            whileTyping: true,
          ),
          KeyBinding(
            const SingleActivator(LogicalKeyboardKey.escape),
            // Escape leaves select mode first (m6-design §3.1).
            () => switch ((selection, progress)) {
              (_, _?) => null, // preparing photos: wait
              (_?, null) => selectMode.end(),
              (null, null) => context.go(Routes.projectList),
            },
          ),
        ],
        child: Scaffold(
          appBar: selection != null && shareKind != null
              ? _selectBar(project, selection.ids, images, shareKind, progress)
              : AppBar(
                  actions: [
                    PopupMenuButton<void>(
                      tooltip: 'More',
                      itemBuilder: (_) => [
                        if (shareKind != null && images.isNotEmpty)
                          PopupMenuItem(
                            onTap: selectMode.start,
                            child: Text(shareKind.menuLabel),
                          ),
                        PopupMenuItem(
                          onTap: () => confirmAndDeleteProject(
                            context,
                            ref,
                            project,
                            beforeDelete: () => context.go(Routes.projectList),
                          ),
                          child: const Text('Delete project'),
                        ),
                      ],
                    ),
                  ],
                ),
          floatingActionButton: selection != null
              ? null
              : FloatingActionButton.extended(
                  tooltip: shortcutTooltip('Add photos', commandKey('O')),
                  onPressed: () => addPhotos(context, ref, project.id),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Add photo'),
                ),
          body: CustomScrollView(
            slivers: [
              // The header is capped and centred on wide windows (m3-design
              // §3.2); the photo grid below stays full width.
              SliverToBoxAdapter(
                child: MaxWidth(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ProjectNameField(
                          key: ValueKey('name-${project.id}'),
                          name: project.name,
                          onSave: (name) =>
                              repository.update(project.id, name: name),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ActionChip(
                              avatar: switch (dimsOf(project.size)) {
                                (final w, final h) => ProportionShape(
                                  width: w,
                                  height: h,
                                ),
                                null => const Icon(
                                  Icons.aspect_ratio,
                                  size: 18,
                                ),
                              },
                              label: Text(sizeLabel(project.size)),
                              tooltip: 'Canvas size',
                              onPressed: () => showSizePicker(
                                context,
                                initial: project.size,
                                defaultUnit: ref.read(
                                  preferredLengthUnitProvider,
                                ),
                                onChanged: (size) =>
                                    repository.update(project.id, size: size),
                              ),
                            ),
                            StatusChip(project: project),
                          ],
                        ),
                        const SizedBox(height: 16),
                        StartNotesField(
                          key: ValueKey('notes-${project.id}'),
                          notes: project.startNotes,
                          onSave: (notes) =>
                              repository.update(project.id, startNotes: notes),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ...projectPhotoSlivers(
                context,
                ref,
                project,
                referenceSlot: _referenceSlot,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissingProject extends StatelessWidget {
  const _MissingProject();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('This project no longer exists.'),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () => context.go(Routes.projectList),
              child: const Text('Back to projects'),
            ),
          ],
        ),
      ),
    );
  }
}
