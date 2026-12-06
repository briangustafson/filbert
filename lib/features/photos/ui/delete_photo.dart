import 'package:material_ui/material_ui.dart';

import '../data/image_repository.dart';

/// Asks, then deletes (tombstones) the photo (m1-design §3.5). True if it
/// was deleted.
///
/// [beforeDelete] runs after confirmation and before the delete, e.g. to
/// show the next photo.
Future<bool> confirmAndDeletePhoto(
  BuildContext context,
  ImageRepository repository,
  String imageId, {
  VoidCallback? beforeDelete,
}) async {
  final confirmed = await confirmDeletePhoto(context);
  if (!confirmed || !context.mounted) return false;
  beforeDelete?.call();
  await repository.delete(imageId);
  return true;
}

/// Asks "Delete this photo?"; true if the user chose Delete.
Future<bool> confirmDeletePhoto(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete this photo?'),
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
  return confirmed == true;
}
