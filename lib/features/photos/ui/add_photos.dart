import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/adaptive_sheet.dart';
import '../../../app/routes.dart';
import '../../../core/settings/app_settings.dart';
import '../../autocrop/review_queue.dart';
import '../../projects/data/project_providers.dart';
import '../../projects/domain/project.dart';
import '../../../core/auth/auth_service.dart';
import '../data/google_photos_import.dart';
import '../data/google_photos_picker.dart';
import '../data/photo_imports.dart';
import '../data/photo_source.dart';
import '../domain/project_image.dart';
import 'google_photos_dialog.dart';

enum PhotoSourceChoice { camera, device, googlePhotos }

/// Bottom sheet: Take photo / Choose from device, or on the Mac Choose
/// files / Google Photos (m3-design §9). Null if dismissed.
Future<PhotoSourceChoice?> showPhotoSourceSheet(
  BuildContext context, {
  required String title,
  bool camera = true,
  bool googlePhotos = false,
}) => showAdaptiveSheet<PhotoSourceChoice>(
  context,
  builder: (context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (camera)
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take photo'),
            onTap: () => Navigator.pop(context, PhotoSourceChoice.camera),
          ),
        ListTile(
          leading: Icon(
            camera ? Icons.photo_library_outlined : Icons.folder_open_outlined,
          ),
          // Without a camera, this is the Mac's file picker.
          title: Text(camera ? 'Choose from device' : 'Choose files'),
          onTap: () => Navigator.pop(context, PhotoSourceChoice.device),
        ),
        if (googlePhotos)
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Google Photos'),
            onTap: () => Navigator.pop(context, PhotoSourceChoice.googlePhotos),
          ),
        const SizedBox(height: 8),
      ],
    ),
  ),
);

/// Asks where photos come from (straight to the picker when it's the only
/// choice), then adds them to [projectId]'s grid (several
/// allowed) or as its reference (one), and opens what follows an add
/// ([afterAddRoute]). Reports failures in a snackbar.
Future<void> addPhotos(
  BuildContext context,
  WidgetRef ref,
  String projectId, {
  bool asReference = false,
}) async {
  final camera = ref.read(photoSourceProvider).canTakePhoto;
  final googlePhotos = ref.read(googlePhotosAvailableProvider);
  final choice = camera || googlePhotos
      ? await showPhotoSourceSheet(
          context,
          title: asReference ? 'Add reference' : 'Add photos',
          camera: camera,
          googlePhotos: googlePhotos,
        )
      : PhotoSourceChoice.device;
  if (choice == null || !context.mounted) return;
  if (choice == PhotoSourceChoice.googlePhotos) {
    return _addFromGooglePhotos(
      context,
      ref,
      projectId,
      asReference: asReference,
    );
  }
  final messenger = ScaffoldMessenger.of(context);
  final imports = ref.read(photoImportsProvider.notifier);
  try {
    final result = await switch (choice) {
      PhotoSourceChoice.camera => imports.takePhoto(
        projectId,
        asReference: asReference,
      ),
      PhotoSourceChoice.device || PhotoSourceChoice.googlePhotos =>
        imports.pickFromDevice(projectId, asReference: asReference),
    };
    if (result.failed > 0) {
      messenger.showSnackBar(
        SnackBar(content: Text(failedMessage(result.failed))),
      );
    }
    final next = await afterAddRoute(
      ref,
      projectId,
      result.added,
      asReference: asReference,
    );
    if (next != null && context.mounted) context.go(next);
  } on Exception catch (e) {
    debugPrint('Adding photos failed: $e');
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          choice == PhotoSourceChoice.camera
              ? "Couldn't open the camera."
              : "Couldn't open your photos.",
        ),
      ),
    );
  }
}

/// Picks in Google Photos (m3-design §9), signing in first if needed,
/// then adds the photos as [addPhotos] does.
Future<void> _addFromGooglePhotos(
  BuildContext context,
  WidgetRef ref,
  String projectId, {
  required bool asReference,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) =>
      messenger.showSnackBar(SnackBar(content: Text(message)));
  try {
    if (!await ref.read(googlePhotosImportProvider).connect()) return;
  } on AuthFailed catch (e) {
    debugPrint('Google Photos sign-in failed: $e');
    say("Couldn't sign in to Google.");
    return;
  }
  if (!context.mounted) return;
  final outcome = await showGooglePhotosDialog(context, single: asReference);
  if (!context.mounted) return;
  switch (outcome) {
    case null:
      return;
    case GooglePhotosFailed(:final failure):
      say(googlePhotosMessage(failure));
    case GooglePhotosPicked(:final done):
      if (done.skipped > 0) {
        say(
          done.skipped == 1
              ? 'A video was skipped: Filbert adds photos only.'
              : '${done.skipped} videos were skipped: Filbert adds photos '
                    'only.',
        );
      }
      if (done.photos.isEmpty) return;
      await addDroppedPhotos(
        context,
        ref,
        projectId,
        done.photos,
        asReference: asReference,
      );
  }
}

/// What to tell the user when Google Photos fails.
String googlePhotosMessage(GooglePhotosFailure failure) => switch (failure) {
  GooglePhotosFailure.offline => "Couldn't reach Google Photos.",
  GooglePhotosFailure.notAuthorized => "Google Photos wasn't connected.",
  GooglePhotosFailure.noPhotosAccount =>
    'This Google account has no Google Photos.',
  GooglePhotosFailure.timedOut =>
    'Choosing in Google Photos took too long. Try again.',
  GooglePhotosFailure.other => "Couldn't get your photos from Google Photos.",
};

/// Adds photos dropped on the project screen (m3-design §3.4), or
/// downloaded from Google Photos (§9), to the grid, or the first as the
/// reference, then as [addPhotos].
Future<void> addDroppedPhotos(
  BuildContext context,
  WidgetRef ref,
  String projectId,
  List<PickedPhoto> photos, {
  bool asReference = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await ref
      .read(photoImportsProvider.notifier)
      .addPicked(projectId, photos, asReference: asReference);
  if (result.failed > 0) {
    messenger.showSnackBar(
      SnackBar(content: Text(failedMessage(result.failed))),
    );
  }
  final next = await afterAddRoute(
    ref,
    projectId,
    result.added,
    asReference: asReference,
  );
  if (next != null && context.mounted) context.go(next);
}

/// Starts a project from photos dropped on the project list (m3-design
/// §3.4): the first is the reference, the rest photos. Opens it, then what
/// follows adding the photos.
Future<void> startProjectFromDrop(
  BuildContext context,
  WidgetRef ref,
  List<PickedPhoto> photos,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final created = await ref
      .read(photoImportsProvider.notifier)
      .newProjectFromDropped(photos);
  final failed = created.result.failed;
  if (failed == photos.length) {
    messenger.showSnackBar(SnackBar(content: Text(failedMessage(failed))));
    return;
  }
  if (failed > 0) {
    messenger.showSnackBar(SnackBar(content: Text(failedMessage(failed))));
  }
  if (!context.mounted) return;
  context.go(Routes.project(created.projectId));
  final next = await afterAddRoute(
    ref,
    created.projectId,
    created.result.added,
  );
  if (next != null && context.mounted) context.go(next);
}

String failedMessage(int failed) => failed == 1
    ? "1 photo couldn't be added."
    : "$failed photos couldn't be added.";

/// What opens after photos are added (m1-design §3.6), or null: Crop with
/// Find canvas for each new grid photo in turn if "Auto-crop photos when
/// added" is on, or Crop at the project's ratio for a new reference if the
/// project has a size or ratio.
Future<String?> afterAddRoute(
  WidgetRef ref,
  String projectId,
  List<ProjectImage> added, {
  bool asReference = false,
}) async {
  if (added.isEmpty) return null;
  if (asReference) {
    final project = await ref.read(projectProvider(projectId).future);
    if (project == null || project.size is NoSize) return null;
    return Routes.crop(projectId, added.first.id, afterAdd: true);
  }
  // From the store: appSettingsProvider may have no listener here, and an
  // unlistened provider is paused (Riverpod 3), so its future never completes.
  final settings = await ref.read(settingsStoreProvider).watch().first;
  if (!settings.autoCropOnAdd) return null;
  return Routes.crop(
    projectId,
    added.first.id,
    queue: ReviewQueue.start([for (final image in added) image.id]),
    findCanvas: true,
  );
}
