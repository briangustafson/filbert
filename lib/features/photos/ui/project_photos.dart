import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/layout.dart';
import '../../../app/routes.dart';
import '../../../app/shortcuts.dart';
import '../../../core/imaging/render_geometry.dart';
import '../../../core/settings/app_settings.dart';
import '../../projects/domain/project.dart';
import '../../share/domain/share_selection.dart';
import '../../share/ui/select_mode.dart';
import '../data/image_providers.dart';
import '../data/image_repository.dart';
import '../data/photo_imports.dart';
import '../domain/project_image.dart';
import 'add_photos.dart';
import 'delete_photo.dart';
import 'image_thumbnail.dart';
import 'photo_date.dart';

/// The project's reference slot and photos (m1-design §3.3), as slivers
/// for the project screen. The photos show as a grid or, by the device's
/// setting, a list with their dates.
///
/// [referenceSlot] marks the empty reference slot, where a drop sets the
/// reference (m3-design §3.4).
///
/// In select mode (m6-design §3.2) a tap ticks a photo instead of opening
/// it, each photo shows its tick, and deleting by key or swipe is off.
List<Widget> projectPhotoSlivers(
  BuildContext context,
  WidgetRef ref,
  Project project, {
  Key? referenceSlot,
}) {
  final images = ref.watch(projectImagesProvider(project.id));
  final progress = ref.watch(
    photoImportsProvider.select((imports) => imports[project.id]),
  );
  final all = images.value ?? const <ProjectImage>[];
  // A deleted reference keeps its pointer (so Undo restores it) but isn't
  // live, so it isn't found here and the slot shows as empty.
  final reference = all
      .where((i) => i.id == project.referenceImageId)
      .firstOrNull;
  final grid = [
    for (final i in all)
      if (i.id != reference?.id) i,
  ];
  final selection = ref.watch(shareSelectModeProvider(project.id));
  final selectMode = ref.read(shareSelectModeProvider(project.id).notifier);
  final textTheme = Theme.of(context).textTheme;
  final asList =
      ref.watch(appSettingsProvider.select((s) => s.value?.photosAsList)) ??
      false;

  return [
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      sliver: SliverToBoxAdapter(
        child: Text('Reference', style: textTheme.titleSmall),
      ),
    ),
    SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverToBoxAdapter(
        child: reference == null
            ? _EmptyReference(
                key: referenceSlot,
                onAdd: () =>
                    addPhotos(context, ref, project.id, asReference: true),
              )
            : _DeleteKey(
                image: reference,
                enabled: selection == null,
                child: _ReferenceTile(
                  project: project,
                  image: reference,
                  selection: selection,
                  onTick: () => selectMode.toggle(reference.id),
                ),
              ),
      ),
    ),
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Photos', style: textTheme.titleSmall)),
                IconButton(
                  key: const ValueKey('photos-view'),
                  tooltip: asList ? 'Show as grid' : 'Show as list',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(asList ? Icons.grid_view : Icons.view_list),
                  onPressed: () =>
                      ref.read(settingsStoreProvider).setPhotosAsList(!asList),
                ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 8),
              _ImportProgressBar(progress: progress),
            ],
          ],
        ),
      ),
    ),
    if (images.hasValue && grid.isEmpty)
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(
          child: Text(
            isDesktop
                ? 'No photos yet. Click Add photo, or drop photos here.'
                : 'No photos yet. Tap Add photo to add progress shots.',
            style: textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      )
    else if (asList)
      SliverPadding(
        // Bottom padding keeps the last row clear of the FAB.
        padding: const EdgeInsets.only(bottom: 96),
        sliver: _PhotoList(
          images: grid,
          finalImageId: project.finalImageId,
          selection: selection,
          onTick: selectMode.toggle,
        ),
      )
    else
      SliverPadding(
        // Bottom padding keeps the last row clear of the FAB.
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        sliver: SliverGrid.builder(
          // Bigger thumbnails on wide windows (m3-design §3.2).
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: WindowWidth.of(context).isCompact ? 140 : 180,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: grid.length,
          itemBuilder: (context, i) => _DeleteKey(
            key: ValueKey(grid[i].id),
            image: grid[i],
            enabled: selection == null,
            child: _PhotoTile(
              image: grid[i],
              isFinal: grid[i].id == project.finalImageId,
              selection: selection,
              onTick: () => selectMode.toggle(grid[i].id),
            ),
          ),
        ),
      ),
  ];
}

/// Delete (or Backspace) deletes the photo while its tile has keyboard
/// focus, after asking (m3-design §3.3); not while [enabled] is false
/// (select mode).
class _DeleteKey extends ConsumerWidget {
  const _DeleteKey({
    super.key,
    required this.image,
    this.enabled = true,
    required this.child,
  });

  final ProjectImage image;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled) return child;
    void delete() => confirmAndDeletePhoto(
      context,
      ref.read(imageRepositoryProvider),
      image.id,
    );
    return KeyBindings(
      scope: false,
      bindings: [
        KeyBinding(const SingleActivator(LogicalKeyboardKey.delete), delete),
        KeyBinding(const SingleActivator(LogicalKeyboardKey.backspace), delete),
      ],
      child: child,
    );
  }
}

class _EmptyReference extends StatelessWidget {
  const _EmptyReference({super.key, required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onAdd,
        child: SizedBox(
          height: 120,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.add_photo_alternate_outlined,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              const Text('Add reference'),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReferenceTile extends ConsumerWidget {
  const _ReferenceTile({
    required this.project,
    required this.image,
    required this.selection,
    required this.onTick,
  });

  final Project project;
  final ProjectImage image;

  /// Non-null in select mode.
  final ShareSelection? selection;
  final VoidCallback onTick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The tile has the edited view's proportions.
    final (w, h) = RenderPlan.forEdits(
      sourceWidth: image.width,
      sourceHeight: image.height,
      edits: image.edits,
      maxLongEdge: 1000,
    ).outputSize;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: AspectRatio(
          aspectRatio: w / h,
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                InkWell(
                  onTap: selection != null
                      ? onTick
                      : () => context.go(Routes.photo(project.id, image.id)),
                  child: Semantics(
                    label: 'Reference photo',
                    image: true,
                    selected: selection?.numberOf(image.id) != null,
                    child: ImageThumbnail(image: image),
                  ),
                ),
                ..._tickLayers(selection, image.id),
                if (image.id == project.finalImageId)
                  const _FinalBadge.corner(),
                if (selection == null)
                  PositionedDirectional(
                    top: 4,
                    end: 4,
                    child: PopupMenuButton<_ReferenceAction>(
                      tooltip: 'Reference options',
                      style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.surface
                            .withValues(alpha: 0.8),
                      ),
                      onSelected: (action) => switch (action) {
                        _ReferenceAction.replace => addPhotos(
                          context,
                          ref,
                          project.id,
                          asReference: true,
                        ),
                        _ReferenceAction.remove =>
                          ref
                              .read(imageRepositoryProvider)
                              .setAsReference(project.id, null),
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: _ReferenceAction.replace,
                          child: Text('Replace'),
                        ),
                        PopupMenuItem(
                          value: _ReferenceAction.remove,
                          child: Text('Remove'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _ReferenceAction { replace, remove }

/// In select mode, a ticked photo's tint and the tick circle in its top
/// corner (m6-design §3.2); nothing otherwise.
List<Widget> _tickLayers(ShareSelection? selection, String imageId) {
  if (selection == null) return const [];
  final number = selection.numberOf(imageId);
  return [
    if (number != null) const ShareTint(),
    PositionedDirectional(
      top: 6,
      start: 6,
      child: IgnorePointer(
        child: ShareTick(key: ValueKey('share-tick-$imageId'), number: number),
      ),
    ),
  ];
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.image,
    required this.isFinal,
    required this.selection,
    required this.onTick,
  });

  final ProjectImage image;

  /// The project's final painting: shows the badge (m7-design §3.3).
  final bool isFinal;

  /// Non-null in select mode.
  final ShareSelection? selection;
  final VoidCallback onTick;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Photo',
      image: true,
      button: true,
      selected: selection?.numberOf(image.id) != null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageThumbnail(image: image),
            ..._tickLayers(selection, image.id),
            if (isFinal) const _FinalBadge.corner(),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: selection != null
                    ? onTick
                    : () => context.go(Routes.photo(image.projectId, image.id)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The photos as a list, most recently taken first (by capture time, or
/// when added if it has none), each with its date. Swiping a row left
/// deletes the photo after asking (m1-design §3.3), except in select mode.
class _PhotoList extends ConsumerStatefulWidget {
  const _PhotoList({
    required this.images,
    required this.finalImageId,
    required this.selection,
    required this.onTick,
  });

  final List<ProjectImage> images;
  final String? finalImageId;

  /// Non-null in select mode.
  final ShareSelection? selection;
  final ValueChanged<String> onTick;

  @override
  ConsumerState<_PhotoList> createState() => _PhotoListState();
}

class _PhotoListState extends ConsumerState<_PhotoList> {
  /// Swiped away and being deleted: hidden until the photos update, as a
  /// dismissed row must leave the list at once.
  final _dismissed = <String>{};

  @override
  void didUpdateWidget(_PhotoList old) {
    super.didUpdateWidget(old);
    final ids = {for (final i in widget.images) i.id};
    _dismissed.retainAll(ids);
  }

  static DateTime _taken(ProjectImage i) => i.capturedAt ?? i.createdAt;

  @override
  Widget build(BuildContext context) {
    final rows =
        [
          for (final i in widget.images)
            if (!_dismissed.contains(i.id)) i,
        ]..sort((a, b) {
          final order = _taken(b).compareTo(_taken(a));
          return order != 0 ? order : b.id.compareTo(a.id);
        });
    final colors = Theme.of(context).colorScheme;
    return SliverList.builder(
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final image = rows[i];
        return Dismissible(
          key: ValueKey('photo-row-${image.id}'),
          direction: widget.selection == null
              ? DismissDirection.endToStart
              : DismissDirection.none,
          background: ColoredBox(
            color: colors.error,
            child: Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 24),
                child: Icon(Icons.delete, color: colors.onError),
              ),
            ),
          ),
          confirmDismiss: (_) => confirmDeletePhoto(context),
          onDismissed: (_) {
            setState(() => _dismissed.add(image.id));
            ref.read(imageRepositoryProvider).delete(image.id);
          },
          child: _DeleteKey(
            image: image,
            enabled: widget.selection == null,
            child: _PhotoRow(
              image: image,
              isFinal: image.id == widget.finalImageId,
              selection: widget.selection,
              onTick: () => widget.onTick(image.id),
            ),
          ),
        );
      },
    );
  }
}

class _PhotoRow extends StatelessWidget {
  const _PhotoRow({
    required this.image,
    required this.isFinal,
    required this.selection,
    required this.onTick,
  });

  final ProjectImage image;
  final bool isFinal;

  /// Non-null in select mode: the tick sits at the row's start.
  final ShareSelection? selection;
  final VoidCallback onTick;

  @override
  Widget build(BuildContext context) {
    final when = photoDateTime(
      image.capturedAt ?? image.createdAt,
      MaterialLocalizations.of(context),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final label = image.capturedAt == null ? 'Added $when' : when;
    final selection = this.selection;
    return Semantics(
      label: isFinal ? 'Photo, $label, final painting' : 'Photo, $label',
      button: true,
      selected: selection?.numberOf(image.id) != null,
      excludeSemantics: true,
      child: InkWell(
        onTap: selection != null
            ? onTick
            : () => context.go(Routes.photo(image.projectId, image.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              if (selection != null) ...[
                ShareTick(
                  key: ValueKey('share-tick-${image.id}'),
                  number: selection.numberOf(image.id),
                ),
                const SizedBox(width: 16),
              ],
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox.square(
                  dimension: 64,
                  child: ImageThumbnail(image: image),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              if (isFinal) ...[const SizedBox(width: 8), const _FinalBadge()],
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportProgressBar extends StatelessWidget {
  const _ImportProgressBar({required this.progress});

  final ImportProgress progress;

  @override
  Widget build(BuildContext context) {
    final current = (progress.done + 1).clamp(1, progress.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          progress.total == 1
              ? 'Adding photo…'
              : 'Adding $current of ${progress.total}…',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(value: progress.done / progress.total),
      ],
    );
  }
}

/// Marks the final painting (m7-design §3.3): a small label, in a
/// thumbnail's bottom corner or after a list row's date.
class _FinalBadge extends StatelessWidget {
  const _FinalBadge() : _corner = false;

  /// In a thumbnail's bottom-start corner.
  const _FinalBadge.corner() : _corner = true;

  final bool _corner;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final badge = Container(
      key: const ValueKey('final-badge'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.inverseSurface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'Final',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: colors.onInverseSurface),
      ),
    );
    if (!_corner) return badge;
    return PositionedDirectional(
      bottom: 6,
      start: 6,
      child: IgnorePointer(child: badge),
    );
  }
}
