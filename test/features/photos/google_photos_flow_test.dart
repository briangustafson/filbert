// Adding photos from Google Photos on the Mac (m3-design §9): the source
// sheet, the waiting dialog, and what lands in the project.
import 'package:filbert/app/routes.dart';
import 'package:filbert/core/auth/auth_service.dart';
import 'package:filbert/core/imaging/image_origin.dart';
import 'package:filbert/features/photos/data/google_photos_import.dart';
import 'package:filbert/features/photos/data/google_photos_picker.dart';
import 'package:filbert/features/photos/data/photo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_photos.dart';
import '../../support/fake_project_repository.dart';
import '../../support/pump_app.dart';

final _uri = Uri.parse('https://photos.google.com/picker/s1/autoclose');

void main() {
  late FakeProjectRepository projects;
  late FakeImageRepository images;
  late FakePhotoSource source;
  late FakeGooglePhotosImport google;
  late String projectId;

  setUp(() {
    projects = FakeProjectRepository();
    images = FakeImageRepository(projects);
    source = FakePhotoSource()..canTakePhoto = false;
    google = FakeGooglePhotosImport();
    projectId = projects.seed('Still life').id;
  });

  Future<void> pump(WidgetTester tester, {bool googlePhotos = true}) =>
      pumpFilbertApp(
        tester,
        projects: projects,
        images: images,
        photoSource: source,
        googlePhotos: googlePhotos ? google : null,
        initialLocation: Routes.project(projectId),
      );

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Opens Google Photos from [button] and waits in the dialog.
  Future<void> openGooglePhotos(
    WidgetTester tester, {
    String button = 'Add photo',
  }) async {
    await pump(tester);
    await tapText(tester, button);
    await tapText(tester, 'Google Photos');
    google.progress.add(GooglePhotosWaiting(_uri));
    await tester.pump();
  }

  testWidgets('the Mac offers Choose files and Google Photos', (tester) async {
    await pump(tester);
    await tapText(tester, 'Add photo');
    expect(find.text('Choose files'), findsOneWidget);
    expect(find.text('Google Photos'), findsOneWidget);
    expect(find.text('Take photo'), findsNothing);

    source.nextPicks = [picked('a.jpg')];
    await tapText(tester, 'Choose files');
    expect(source.calls.last, 'pickFromDevice multiple=true');
  });

  testWidgets('picked photos are downloaded, then added', (tester) async {
    await openGooglePhotos(tester);
    expect(google.calls, ['connect', 'pick single=false']);
    expect(
      find.text(
        'Choose photos in Google Photos, in your browser, then click Done.',
      ),
      findsOneWidget,
    );

    await tapText(tester, 'Open again');
    expect(google.calls.last, 'reopen $_uri');

    google.progress.add(const GooglePhotosDownloading(1, 2));
    await tester.pump();
    expect(find.text('Downloading 2 of 2…'), findsOneWidget);

    google.progress.add(
      const GooglePhotosDone([
        PickedPhoto(path: '/gp/a.jpg', origin: ImageOrigin.googlePhotos),
        PickedPhoto(path: '/gp/b.jpg', origin: ImageOrigin.googlePhotos),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(images.imagesOf(projectId), hasLength(2));
    expect(images.calls.last, 'import $projectId 1');
  });

  testWidgets('the reference takes one photo', (tester) async {
    await openGooglePhotos(tester, button: 'Add reference');
    expect(google.calls.last, 'pick single=true');
    expect(
      find.text(
        'Choose a photo in Google Photos, in your browser, then click Done.',
      ),
      findsOneWidget,
    );
    google.progress.add(
      const GooglePhotosDone([
        PickedPhoto(path: '/gp/r.jpg', origin: ImageOrigin.googlePhotos),
      ]),
    );
    await tester.pumpAndSettle();
    expect(images.calls.last, 'import $projectId 1 ref');
  });

  testWidgets('Cancel stops it', (tester) async {
    await openGooglePhotos(tester);
    await tapText(tester, 'Cancel');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(google.calls.last, 'cancelled');
    expect(images.imagesOf(projectId), isEmpty);
  });

  testWidgets('videos are skipped, with a note', (tester) async {
    await openGooglePhotos(tester);
    google.progress.add(const GooglePhotosDone([], skipped: 2));
    await tester.pumpAndSettle();
    expect(
      find.text('2 videos were skipped: Filbert adds photos only.'),
      findsOneWidget,
    );
  });

  testWidgets('a failure says what went wrong', (tester) async {
    await openGooglePhotos(tester);
    google.progress.addError(
      const GooglePhotosException(GooglePhotosFailure.offline),
    );
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(AlertDialog, "Couldn't reach Google Photos."),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('declining access opens nothing', (tester) async {
    google.connects = false;
    await pump(tester);
    await tapText(tester, 'Add photo');
    await tapText(tester, 'Google Photos');
    expect(google.calls, ['connect']);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a failed sign-in says so', (tester) async {
    google.connectFailure = const AuthFailed('test');
    await pump(tester);
    await tapText(tester, 'Add photo');
    await tapText(tester, 'Google Photos');
    expect(find.text("Couldn't sign in to Google."), findsOneWidget);
  });

  testWidgets('without Google Photos, the Mac opens the picker directly', (
    tester,
  ) async {
    source.nextPicks = [picked('a.jpg')];
    await pump(tester, googlePhotos: false);
    await tapText(tester, 'Add photo');
    expect(find.text('Google Photos'), findsNothing);
    expect(source.calls.last, 'pickFromDevice multiple=true');
  });
}
