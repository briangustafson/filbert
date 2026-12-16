import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../photos/data/image_providers.dart';
import '../data/project_repository.dart';
import '../domain/project.dart';
import 'final_painting_picker.dart';

/// Each status's icon (m7-design §3.1).
IconData statusIcon(ProjectStatus status) => switch (status) {
  ProjectStatus.todo => Icons.radio_button_unchecked,
  ProjectStatus.inProgress => Icons.timelapse,
  ProjectStatus.completed => Icons.check_circle_outline,
};

/// The project's status beside its size; tapping it offers the three
/// statuses (m7-design §3.1). Choosing Completed asks for the final painting
/// first when the project has photos and none is set (§3.2).
class StatusChip extends ConsumerWidget {
  const StatusChip({super.key, required this.project});

  final Project project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MenuAnchor(
      menuChildren: [
        for (final status in ProjectStatus.values)
          MenuItemButton(
            key: ValueKey('status-${status.name}'),
            leadingIcon: Icon(statusIcon(status)),
            trailingIcon: status == project.status
                ? const Icon(Icons.check, semanticLabel: 'Current')
                : null,
            onPressed: () => _choose(context, ref, status),
            child: Text(status.label),
          ),
      ],
      builder: (context, menu, _) => ActionChip(
        key: const ValueKey('status-chip'),
        avatar: Icon(statusIcon(project.status), size: 18),
        label: Text(project.status.label),
        tooltip: 'Status',
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    ProjectStatus status,
  ) async {
    if (status == project.status) return;
    final repository = ref.read(projectRepositoryProvider);
    final images =
        ref.read(projectImagesProvider(project.id)).value ?? const [];
    final hasFinal = images.any((i) => i.id == project.finalImageId);
    if (status != ProjectStatus.completed || images.isEmpty || hasFinal) {
      await repository.setStatus(project.id, status);
      return;
    }
    final choice = await showFinalPaintingPicker(context, images);
    switch (choice) {
      case null:
        return;
      case FinalPaintingSkipped():
        await repository.setStatus(project.id, status);
      case FinalPaintingPicked(:final imageId):
        await repository.setStatus(project.id, status, finalImageId: imageId);
    }
  }
}
