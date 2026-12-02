import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/project_repository.dart';
import '../domain/project.dart';

/// Confirms, then deletes (tombstones) [project].
///
/// [beforeDelete] runs after confirmation and before the delete, e.g. to
/// leave the project's own screen.
Future<void> confirmAndDeleteProject(
  BuildContext context,
  WidgetRef ref,
  Project project, {
  VoidCallback? beforeDelete,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Delete “${project.name}”?'),
      content: const Text('The project and its photos will be removed.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final repository = ref.read(projectRepositoryProvider);
  beforeDelete?.call();
  await repository.delete(project.id);
}
