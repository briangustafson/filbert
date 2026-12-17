import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/messages.dart';
import '../../../app/routes.dart';
import '../../../app/shortcuts.dart';
import '../../../core/settings/app_settings.dart';
import '../../photos/data/image_providers.dart';
import '../../photos/data/photo_imports.dart';
import '../../photos/data/photo_source.dart';
import '../../photos/domain/project_image.dart';
import '../../photos/ui/add_photos.dart';
import '../../photos/ui/photo_drop.dart';
import '../../photos/ui/image_thumbnail.dart';
import '../../sync/data/sync_providers.dart';
import '../../sync/ui/conflicts_screen.dart';
import '../data/project_providers.dart';
import '../data/project_repository.dart';
import '../domain/project.dart';
import 'delete_project.dart';

/// Home screen: the user's projects, newest first (m1-design §3.2).
class ProjectListScreen extends ConsumerWidget {
  const ProjectListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectListProvider);
    final covers = ref.watch(projectCoversProvider).value ?? const {};
    final filter =
        ref.watch(appSettingsProvider.select((s) => s.value?.projectFilter)) ??
        ProjectFilter.all;
    // Return opens a focused project: the cards are buttons.
    return PhotoDropTarget(
      hint: (_) => 'Drop to start a project',
      onDrop: (photos, _) => startProjectFromDrop(context, ref, photos),
      child: KeyBindings(
        bindings: [
          KeyBinding(
            command(LogicalKeyboardKey.keyN),
            () => _createProject(context, ref),
            whileTyping: true,
          ),
        ],
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Projects'),
            actions: [
              // Changed here and on another device (m3-design §7.2).
              const ConflictsBadge(),
              if (ref.watch(photoSourceProvider).canTakePhoto)
                IconButton(
                  tooltip: 'Take photo',
                  icon: const Icon(Icons.photo_camera_outlined),
                  onPressed: () => _takePhoto(context, ref),
                ),
              PopupMenuButton<void>(
                tooltip: 'More',
                itemBuilder: (context) => [
                  PopupMenuItem(
                    onTap: () => context.go(Routes.settings),
                    child: const Text('Settings'),
                  ),
                ],
              ),
            ],

            // Photos from other devices downloading (m3-design §7.1).
            bottom: ref.watch(downloadingProvider).value ?? false
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(2),
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      semanticsLabel: 'Downloading photos',
                    ),
                  )
                : null,
          ),
          floatingActionButton: FloatingActionButton.extended(
            tooltip: shortcutTooltip('New project', commandKey('N')),
            onPressed: () => _createProject(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('New project'),
          ),
          body: switch (projects) {
            AsyncData(:final value) when value.isEmpty => const _EmptyState(),
            AsyncData(:final value) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FilterSwitch(
                  filter: filter,
                  onChanged: (f) =>
                      ref.read(settingsStoreProvider).setProjectFilter(f),
                ),
                Expanded(
                  child: switch ([
                    for (final p in value)
                      if (filter.status == null || p.status == filter.status) p,
                  ]) {
                    final shown when shown.isEmpty => _NoneShown(filter),
                    final shown => _ProjectGrid(
                      projects: shown,
                      covers: covers,
                      onOpen: (p) => context.go(Routes.project(p.id)),
                      onDelete: (p) => confirmAndDeleteProject(context, ref, p),
                    ),
                  },
                ),
              ],
            ),
            AsyncError() => const Center(
              child: Text("Couldn't load projects."),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }

  Future<void> _createProject(BuildContext context, WidgetRef ref) async {
    final project = await ref.read(projectRepositoryProvider).create();
    if (context.mounted) context.go(Routes.project(project.id));
  }

  /// Camera first: a project is created only once there's a photo for it.
  Future<void> _takePhoto(BuildContext context, WidgetRef ref) async {
    final navigator = rootNavigator(context);
    try {
      final created = await ref
          .read(photoImportsProvider.notifier)
          .takePhotoForNewProject();
      if (created == null) return;
      if (created.result.added.isEmpty) {
        await showMessage(navigator, failedMessage(created.result.failed));
      } else if (context.mounted) {
        context.go(Routes.project(created.projectId));
        final next = await afterAddRoute(
          ref,
          created.projectId,
          created.result.added,
        );
        if (next != null && context.mounted) context.go(next);
      }
    } on Exception catch (e) {
      debugPrint('Take photo failed: $e');
      await showMessage(navigator, "Couldn't open the camera.");
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.palette_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text('No projects yet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final line in const [
              'Tap New project to start one.',
              'Or take a photo to start a project with it.',
            ])
              Text(
                line,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }
}

/// All · To do · In progress · Completed (m7-design §3.5).
class _FilterSwitch extends StatelessWidget {
  const _FilterSwitch({required this.filter, required this.onChanged});

  final ProjectFilter filter;
  final ValueChanged<ProjectFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: SegmentedButton<ProjectFilter>(
        key: const Key('project-filter'),
        showSelectedIcon: false,
        segments: [
          for (final f in ProjectFilter.values)
            ButtonSegment(value: f, label: Text(f.label, softWrap: false)),
        ],
        selected: {filter},
        onSelectionChanged: (s) => onChanged(s.single),
      ),
    );
  }
}

/// The chosen filter matches no project.
class _NoneShown extends StatelessWidget {
  const _NoneShown(this.filter);

  final ProjectFilter filter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          switch (filter.status) {
            ProjectStatus.todo => 'No projects to do.',
            ProjectStatus.inProgress => 'No projects in progress.',
            ProjectStatus.completed => 'No completed projects.',
            null => 'No projects yet',
          },
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _ProjectGrid extends StatelessWidget {
  const _ProjectGrid({
    required this.projects,
    required this.covers,
    required this.onOpen,
    required this.onDelete,
  });

  final List<Project> projects;
  final Map<String, ProjectImage> covers;
  final ValueChanged<Project> onOpen;
  final ValueChanged<Project> onDelete;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      // Bottom padding keeps the last row clear of the FAB.
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.78,
      ),
      itemCount: projects.length,
      itemBuilder: (context, i) => ProjectCard(
        key: ValueKey(projects[i].id),
        project: projects[i],
        cover: covers[projects[i].id],
        onOpen: () => onOpen(projects[i]),
        onDelete: () => onDelete(projects[i]),
      ),
    );
  }
}

class ProjectCard extends StatefulWidget {
  const ProjectCard({
    super.key,
    required this.project,
    this.cover,
    required this.onOpen,
    required this.onDelete,
  });

  final Project project;

  /// Latest photo, else the reference; null shows a placeholder.
  final ProjectImage? cover;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  State<ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<ProjectCard> {
  Offset? _pressPosition;

  Future<void> _showMenu() async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final box = context.findRenderObject()! as RenderBox;
    final at =
        _pressPosition ?? box.localToGlobal(box.size.center(Offset.zero));
    final choice = await showMenu<_CardAction>(
      context: context,
      position: RelativeRect.fromRect(
        at & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: const [
        PopupMenuItem(value: _CardAction.delete, child: Text('Delete')),
      ],
    );
    if (choice == _CardAction.delete) widget.onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final project = widget.project;
    final updated = MaterialLocalizations.of(context)
        .formatShortDate(project.updatedAt.toLocal());
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onOpen,
        onTapDown: (d) => _pressPosition = d.globalPosition,
        onLongPress: _showMenu,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (widget.cover == null)
                    ColoredBox(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: Icon(
                        Icons.image_outlined,
                        size: 40,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    ImageThumbnail(image: widget.cover!),
                  if (project.status == ProjectStatus.completed)
                    const Positioned(top: 6, left: 6, child: _CompletedMark()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.name,
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    updated,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A check over a completed project's cover (m7-design §3.4).
class _CompletedMark extends StatelessWidget {
  const _CompletedMark();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: const Key('completed-mark'),
      decoration: BoxDecoration(
        color: scheme.primary,
        shape: BoxShape.circle,
        border: Border.all(color: scheme.onPrimary, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Icon(
          Icons.check,
          size: 16,
          color: scheme.onPrimary,
          semanticLabel: 'Completed',
        ),
      ),
    );
  }
}

enum _CardAction { delete }
