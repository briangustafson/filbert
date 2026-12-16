import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/messages.dart';
import '../../export/data/render_service.dart';
import '../../export/domain/export_options.dart';
import '../../photos/domain/project_image.dart';
import '../../projects/domain/project.dart';
import '../data/photo_sharer.dart';
import 'select_mode.dart';

/// Sends [photos], in order, by [kind] (m6-design §4): on the Mac the
/// folder is asked for first, so a cancelled dialog renders nothing; each
/// photo is its edited view at full resolution with no aids (§4.3). Select
/// mode ends once they're shared or saved; saved photos are then shown in
/// Finder.
Future<void> sendPhotos(
  BuildContext context,
  WidgetRef ref,
  Project project,
  List<ProjectImage> photos,
  ShareKind kind,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final sharer = ref.read(photoSharerProvider);
  final render = ref.read(renderServiceProvider);
  final mode = ref.read(shareSelectModeProvider(project.id).notifier);

  String? folder;
  List<String>? saved;
  if (kind == ShareKind.folder) {
    folder = await sharer.chooseFolder();
    if (folder == null) return;
  }
  try {
    final files = <File>[
      for (final photo in photos)
        await render.export(photo, const ExportOptions()),
    ];
    if (folder != null) {
      saved = await sharer.saveToFolder(files, folder, project.name);
    } else {
      await sharer.share(files);
    }
  } catch (_) {
    await showMessage(
      navigator,
      kind == ShareKind.folder
          ? "Couldn't save the photos."
          : "Couldn't share the photos.",
    );
    return;
  }
  if (context.mounted) mode.end();
  // The photos shown in Finder, selected (m6-design §4.2). They're saved
  // either way, so a Finder that won't open isn't worth a message.
  if (saved != null) {
    try {
      await sharer.revealInFinder(saved);
    } catch (_) {}
  }
}
