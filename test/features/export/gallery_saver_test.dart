// Saving to DCIM/Camera on Android (m2-design §5.5): the channel call and
// how its errors map. The native side is checked on the emulator.

import 'package:filbert/features/export/data/gallery_saver.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('filbert/gallery');
  final calls = <MethodCall>[];
  PlatformException? failWith;

  setUp(() {
    calls.clear();
    failWith = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (failWith != null) throw failWith!;
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  CameraFolderGallerySaver saver({bool allowed = true}) =>
      CameraFolderGallerySaver(ensurePermission: () async => allowed);

  test('hands the file and its name to the camera folder', () async {
    final file = fixtureImage('no_exif.jpg');
    await saver().save(file, fileName: 'Harbour-20261205-100000.jpg');
    expect(calls.single.method, 'saveToCamera');
    expect(calls.single.arguments, {
      'path': file.path,
      'name': 'Harbour-20261205-100000.jpg',
    });
  });

  test('a refused permission saves nothing', () async {
    await expectLater(
      saver(allowed: false)
          .save(fixtureImage('no_exif.jpg'), fileName: 'a.jpg'),
      throwsA(
        isA<GallerySaveException>().having(
          (e) => e.failure,
          'failure',
          GallerySaveFailure.permissionDenied,
        ),
      ),
    );
    expect(calls, isEmpty);
  });

  for (final (code, failure) in [
    ('permission', GallerySaveFailure.permissionDenied),
    ('no_space', GallerySaveFailure.notEnoughSpace),
    ('failed', GallerySaveFailure.other),
  ]) {
    test('the native "$code" error is ${failure.name}', () async {
      failWith = PlatformException(code: code);
      await expectLater(
        saver().save(fixtureImage('no_exif.jpg'), fileName: 'a.jpg'),
        throwsA(
          isA<GallerySaveException>().having(
            (e) => e.failure,
            'failure',
            failure,
          ),
        ),
      );
    });
  }
}
