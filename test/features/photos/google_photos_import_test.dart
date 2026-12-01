// Picking from Google Photos (m3-design §9): sign-in, the browser, polling,
// downloads, cancelling.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:filbert/core/auth/auth_service.dart';
import 'package:filbert/core/imaging/image_origin.dart';
import 'package:filbert/features/photos/data/google_photos_import.dart';
import 'package:filbert/features/photos/data/google_photos_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/fake_sync.dart';

/// Google, as the flow sees it: the session is picked after [pollsUntilSet]
/// polls.
class _Google {
  var pollsUntilSet = 2;
  var polls = 0;
  var items = <Map<String, Object?>>[
    _item('a'),
    _item('v', type: 'VIDEO'),
    _item('b'),
  ];
  String? timeoutIn = '1799s';

  /// Downloads of these ids fail.
  final failing = <String>{};
  final log = <String>[];
  Map<String, Object?>? created;

  late final client = MockClient((r) async {
    final path = r.url.path;
    log.add('${r.method} $path');
    if (r.method == 'POST' && path == '/v1/sessions') {
      created = jsonDecode(r.body) as Map<String, Object?>;
      return _ok(_session(set: false));
    }
    if (r.method == 'GET' && path == '/v1/sessions/s1') {
      polls++;
      return _ok(_session(set: polls >= pollsUntilSet));
    }
    if (r.method == 'GET' && path == '/v1/mediaItems') {
      return _ok({'mediaItems': items});
    }
    if (r.method == 'DELETE') return http.Response('{}', 200);
    final id = path.substring(1, path.length - 2); // "/<id>=d"
    if (failing.contains(id)) return http.Response('', 500);
    return http.Response.bytes(utf8.encode('photo $id'), 200);
  });

  Map<String, Object?> _session({required bool set}) => {
    'id': 's1',
    'pickerUri': 'https://photos.google.com/picker/s1',
    if (!set) 'pollingConfig': {'pollInterval': '5s', 'timeoutIn': ?timeoutIn},
    'mediaItemsSet': set,
  };
}

Map<String, Object?> _item(String id, {String type = 'PHOTO'}) => {
  'id': id,
  'createTime': '2026-10-04T15:20:00Z',
  'type': type,
  'mediaFile': {
    'baseUrl': 'https://lh3.googleusercontent.com/$id',
    'mimeType': 'image/jpeg',
    'filename': 'IMG_$id.JPG',
  },
};

http.Response _ok(Object json) => http.Response(jsonEncode(json), 200);

void main() {
  late Directory dir;
  late _Google google;
  late FakeAuthService auth;
  late List<Uri> opened;
  late List<Duration> waits;

  GooglePhotosImport flow() => GooglePhotosImport(
    auth: auth,
    picker: GooglePhotosPicker(google.client),
    openUrl: (uri) async {
      opened.add(uri);
      return true;
    },
    tempDir: () async => Directory('${dir.path}/google-photos'),
    wait: (d) async => waits.add(d),
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('filbert_gp_flow');
    google = _Google();
    auth = FakeAuthService();
    opened = [];
    waits = [];
  });
  tearDown(() => dir.deleteSync(recursive: true));

  List<File> downloads() {
    final folder = Directory('${dir.path}/google-photos');
    return folder.existsSync()
        ? folder.listSync().whereType<File>().toList()
        : [];
  }

  group('connect', () {
    test('signs in for Photos, then asks for access', () async {
      expect(await flow().connect(), isTrue);
      expect(auth.calls, ['signIn photos', 'photos']);
    });

    test('signed in already (sync): only asks for access', () async {
      auth.signedIn = const AuthAccount('painter@example.com');
      expect(await flow().connect(), isTrue);
      expect(auth.calls, ['photos']);
    });

    test('cancelling sign-in or declining access', () async {
      auth.picks = null;
      expect(await flow().connect(), isFalse);
      auth
        ..picks = const AuthAccount('painter@example.com')
        ..grantsPhotos = false;
      expect(await flow().connect(), isFalse);
    });
  });

  test('opens the picker, waits, downloads the photos, skips videos', () async {
    final progress = await flow().pick().toList();

    expect(opened, [
      Uri.parse('https://photos.google.com/picker/s1/autoclose'),
    ]);
    expect(google.created, isEmpty, reason: 'no limit');
    expect(waits, [const Duration(seconds: 5), const Duration(seconds: 5)]);

    expect(progress.first, isA<GooglePhotosWaiting>());
    expect(
      [
        for (final p in progress.whereType<GooglePhotosDownloading>())
          '${p.done}/${p.total}',
      ],
      ['0/2', '1/2', '2/2'],
    );
    final done = progress.last as GooglePhotosDone;
    expect(done.skipped, 1);
    expect(done.photos, hasLength(2));
    final photo = done.photos.first;
    expect(photo.origin, ImageOrigin.googlePhotos);
    expect(photo.temporary, isTrue);
    expect(photo.capturedAt, DateTime.utc(2026, 10, 4, 15, 20));
    expect(photo.path, endsWith('.jpg'));
    expect(File(photo.path).readAsStringSync(), 'photo a');

    await pumpEventQueue();
    expect(google.log.last, 'DELETE /v1/sessions/s1');
  });

  test('for the reference, one photo at most', () async {
    await flow().pick(single: true).toList();
    expect(google.created, {
      'pickingConfig': {'maxItemCount': '1'},
    });
  });

  test('stops when Google says time is up', () async {
    google
      ..pollsUntilSet = 1000
      ..timeoutIn = '0s';
    await expectLater(
      flow().pick().toList(),
      throwsA(
        isA<GooglePhotosException>().having(
          (e) => e.failure,
          'failure',
          GooglePhotosFailure.timedOut,
        ),
      ),
    );
    await pumpEventQueue();
    expect(google.log.last, 'DELETE /v1/sessions/s1');
  });

  test('cancelling while waiting deletes the session', () async {
    google.pollsUntilSet = 1000;
    final waiting = Completer<void>();
    final sub = flow().pick().listen((p) {
      if (p is GooglePhotosWaiting) waiting.complete();
    });
    await waiting.future;
    await sub.cancel();
    await pumpEventQueue();
    expect(google.log, contains('DELETE /v1/sessions/s1'));
    expect(google.log.where((l) => l.contains('mediaItems')), isEmpty);
  });

  test('a failed download deletes the others', () async {
    google.failing.add('b');
    await expectLater(
      flow().pick().toList(),
      throwsA(isA<GooglePhotosException>()),
    );
    expect(downloads(), isEmpty);
  });
}
