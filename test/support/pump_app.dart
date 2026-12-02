import 'package:filbert/app/app.dart';
import 'package:filbert/app/router.dart';
import 'package:filbert/core/auth/auth_service.dart';
import 'package:filbert/core/settings/app_settings.dart';
import 'package:filbert/features/sync/data/blob_availability.dart';
import 'package:filbert/features/sync/data/conflicts.dart';
import 'package:filbert/features/sync/data/sync_providers.dart';
import 'package:filbert/features/sync/data/sync_settings.dart';
import 'package:sync_engine/src/testing/fake_remote_store.dart';
import 'package:sync_engine/src/testing/memory_local_store.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:filbert/core/units/unit_preference.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:filbert/features/projects/data/project_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:filbert/features/autocrop/canvas_detection.dart';
import 'package:filbert/features/photos/data/image_renderer.dart';
import 'package:filbert/features/photos/data/image_repository.dart';
import 'package:filbert/features/photos/data/pending_capture.dart';
import 'package:filbert/features/photos/data/photo_source.dart';
import 'package:filbert/features/view_aids/data/palette_service.dart';
import 'package:filbert/features/view_aids/data/view_prefs_repository.dart';
import 'package:filbert/core/platform/system_settings.dart';
import 'package:filbert/features/export/data/export_destination.dart';
import 'package:filbert/features/export/data/gallery_saver.dart';
import 'package:filbert/features/export/data/render_service.dart';
import 'package:filbert/features/photos/data/google_photos_import.dart';

import 'package:filbert/features/ai/data/ai_providers.dart';
import 'package:filbert/features/ai/data/prompt_repository.dart';

import 'fake_ai.dart';
import 'fake_export.dart';
import 'fake_photos.dart';
import 'fake_project_repository.dart';
import 'fake_settings.dart';
import 'fake_sync.dart';
import 'fake_view_aids.dart';

/// Pumps the whole app with in-memory fakes and returns its container.
Future<ProviderContainer> pumpFilbertApp(
  WidgetTester tester, {
  FakeProjectRepository? projects,
  FakeImageRepository? images,
  FakeImageRenderer? renderer,
  FakePhotoSource? photoSource,
  FakeGooglePhotosImport? googlePhotos,
  FakePendingCaptureStore? pendingCapture,
  FakeCanvasDetection? detection,
  LengthUnit preferredUnit = LengthUnit.inches,
  FakeSettingsStore? settings,
  FakeViewPrefsRepository? viewPrefs,
  FakePaletteService? palettes,
  FakeRenderService? exports,
  FakeGallerySaver? gallery,
  ExportDestination? exportDestination,
  FakeSystemSettings? systemSettings,
  FakeAuthService? auth,
  FakeSyncSettingsStore? syncSettings,
  String? initialLocation,
  FakeBlobAvailability? blobAvailability,
  FakeBlobDownloader? downloader,
  FakeConflictRepository? conflicts,
  Stream<void>? localChanges,
  SyncEngine? syncEngine,
  FakePromptRepository? prompts,
  FakeAiProvider? ai,
  List<Override> overrides = const [],
}) async {
  // Off unless a test is about it, so adding photos stays on the project.
  settings ??= FakeSettingsStore(const AppSettings(autoCropOnAdd: false));
  projects ??= FakeProjectRepository();
  final container = ProviderContainer(
    overrides: [
      projectRepositoryProvider.overrideWithValue(projects),
      imageRepositoryProvider.overrideWithValue(
        images ?? FakeImageRepository(projects),
      ),
      imageRendererProvider.overrideWithValue(renderer ?? FakeImageRenderer()),
      photoSourceProvider.overrideWithValue(photoSource ?? FakePhotoSource()),
      // Offered (as on the Mac) only when a test gives one.
      googlePhotosAvailableProvider.overrideWithValue(googlePhotos != null),
      if (googlePhotos != null)
        googlePhotosImportProvider.overrideWithValue(googlePhotos),
      pendingCaptureStoreProvider.overrideWithValue(
        pendingCapture ?? FakePendingCaptureStore(),
      ),
      canvasDetectionProvider.overrideWithValue(
        detection ?? FakeCanvasDetection(),
      ),
      preferredLengthUnitProvider.overrideWithValue(preferredUnit),
      settingsStoreProvider.overrideWithValue(settings),
      viewPrefsRepositoryProvider.overrideWithValue(
        viewPrefs ?? FakeViewPrefsRepository(),
      ),
      paletteServiceProvider.overrideWithValue(
        palettes ?? FakePaletteService(),
      ),
      renderServiceProvider.overrideWithValue(exports ?? FakeRenderService()),
      gallerySaverProvider.overrideWithValue(gallery ?? FakeGallerySaver()),
      if (exportDestination != null)
        exportDestinationProvider.overrideWithValue(exportDestination),
      systemSettingsProvider.overrideWithValue(
        systemSettings ?? FakeSystemSettings(),
      ),
      authServiceProvider.overrideWithValue(auth ?? FakeAuthService()),
      syncSettingsStoreProvider.overrideWithValue(
        syncSettings ?? FakeSyncSettingsStore(),
      ),
      blobAvailabilityServiceProvider.overrideWithValue(
        blobAvailability ?? FakeBlobAvailability(),
      ),
      blobDownloaderProvider.overrideWithValue(
        downloader ?? FakeBlobDownloader(),
      ),
      drivePurgeProvider.overrideWithValue(FakeDrivePurge()),
      conflictRepositoryProvider.overrideWithValue(
        conflicts ?? FakeConflictRepository(),
      ),
      localChangesProvider.overrideWithValue(
        localChanges ?? const Stream.empty(),
      ),
      syncEngineProvider.overrideWithValue(
        syncEngine ??
            SyncEngine(
              local: MemoryLocalStore(),
              remote: FakeRemoteStore(),
              deviceId: 'test-device',
              now: () => 0,
            ),
      ),
      promptRepositoryProvider.overrideWithValue(
        prompts ?? FakePromptRepository(),
      ),
      aiProviderProvider.overrideWithValue(ai ?? FakeAiProvider()),
      ...overrides,
    ],
  );
  if (initialLocation != null) {
    container.read(routerProvider).go(initialLocation);
  }
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const FilbertApp()),
  );
  await tester.pumpAndSettle();
  return container;
}
