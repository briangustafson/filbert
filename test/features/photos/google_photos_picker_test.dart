// The Photos Picker client (m3-design §9) against Google-shaped responses.
import 'dart:convert';
import 'dart:io';

import 'package:filbert/core/auth/google_auth_client.dart';
import 'package:filbert/features/photos/data/google_photos_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _sessionJson = {
  'id': 's1',
  'pickerUri': 'https://photos.google.com/picker/s1',
  'pollingConfig': {'pollInterval': '3.5s', 'timeoutIn': '1799s'},
  'expireTime': '2026-12-01T12:30:00Z',
  'mediaItemsSet': false,
};

Map<String, Object?> _item(String id, {String type = 'PHOTO'}) => {
  'id': id,
  'createTime': '2026-10-04T15:20:00Z',
  'type': type,
  'mediaFile': {
    'baseUrl': 'https://lh3.googleusercontent.com/$id',
    'mimeType': type == 'PHOTO' ? 'image/jpeg' : 'video/mp4',
    'filename': 'IMG_$id.JPG',
    'mediaFileMetadata': {'width': 4000, 'height': 3000},
  },
};

http.Response _ok(Object json) => http.Response(
  jsonEncode(json),
  200,
  headers: {'content-type': 'application/json'},
);

http.Response _error(int status, String reason) => http.Response(
  jsonEncode({
    'error': {'code': status, 'message': 'test', 'status': reason},
  }),
  status,
);

void main() {
  late List<http.Request> requests;
  late http.Response Function(http.Request) respond;

  GooglePhotosPicker picker() => GooglePhotosPicker(
    MockClient((r) async {
      requests.add(r);
      return respond(r);
    }),
  );

  setUp(() => requests = []);

  test('creates a session, limited to one when asked', () async {
    respond = (_) => _ok(_sessionJson);
    final session = await picker().createSession(maxItems: 1);
    expect(session.id, 's1');
    expect(session.pickerUri, 'https://photos.google.com/picker/s1');
    expect(session.mediaItemsSet, isFalse);
    expect(session.pollInterval, const Duration(milliseconds: 3500));
    expect(session.timeoutIn, const Duration(seconds: 1799));

    final r = requests.single;
    expect(r.method, 'POST');
    expect('${r.url}', 'https://photospicker.googleapis.com/v1/sessions');
    expect(jsonDecode(r.body), {
      'pickingConfig': {'maxItemCount': '1'},
    });
  });

  test('without a limit, the body is empty', () async {
    respond = (_) => _ok(_sessionJson);
    await picker().createSession();
    expect(jsonDecode(requests.single.body), isEmpty);
  });

  test('reads a session; a finished one has no polling', () async {
    respond = (_) => _ok({'id': 's1', 'mediaItemsSet': true});
    final session = await picker().session('s1');
    expect(session.mediaItemsSet, isTrue);
    expect(session.pollInterval, isNull);
    expect(
      '${requests.single.url}',
      'https://photospicker.googleapis.com/v1/sessions/s1',
    );
  });

  test('lists the picked items across pages', () async {
    respond = (r) => r.url.queryParameters['pageToken'] == null
        ? _ok({
            'mediaItems': [_item('a'), _item('v', type: 'VIDEO')],
            'nextPageToken': 'p2',
          })
        : _ok({
            'mediaItems': [_item('b')],
          });
    final items = await picker().mediaItems('s1');
    expect([for (final i in items) i.id], ['a', 'v', 'b']);
    expect([for (final i in items) i.isPhoto], [true, false, true]);
    expect(items.first.createTime, DateTime.utc(2026, 10, 4, 15, 20));
    expect(items.first.baseUrl, 'https://lh3.googleusercontent.com/a');
    expect(items.first.filename, 'IMG_a.JPG');
    expect(requests.first.url.queryParameters, {
      'sessionId': 's1',
      'pageSize': '100',
    });
    expect(requests.last.url.queryParameters['pageToken'], 'p2');
  });

  test('downloads the original with =d', () async {
    final dir = Directory.systemTemp.createTempSync('filbert_gp');
    addTearDown(() => dir.deleteSync(recursive: true));
    respond = (_) => http.Response.bytes([1, 2, 3], 200);
    final to = File('${dir.path}/a.jpg');
    await picker().download(PickedMediaItem.fromJson(_item('a')), to);
    expect('${requests.single.url}', 'https://lh3.googleusercontent.com/a=d');
    expect(to.readAsBytesSync(), [1, 2, 3]);
  });

  test('a failed download leaves no file', () async {
    final dir = Directory.systemTemp.createTempSync('filbert_gp');
    addTearDown(() => dir.deleteSync(recursive: true));
    respond = (_) => _error(404, 'NOT_FOUND');
    final to = File('${dir.path}/a.jpg');
    await expectLater(
      picker().download(PickedMediaItem.fromJson(_item('a')), to),
      throwsA(isA<GooglePhotosException>()),
    );
    expect(to.existsSync(), isFalse);
  });

  test('deletes the session, ignoring failures', () async {
    respond = (_) => _error(404, 'NOT_FOUND');
    await picker().deleteSession('s1');
    expect(requests.single.method, 'DELETE');
    expect(
      '${requests.single.url}',
      'https://photospicker.googleapis.com/v1/sessions/s1',
    );
  });

  group('failures', () {
    Future<GooglePhotosFailure> failureOf(http.Response response) async {
      respond = (_) => response;
      try {
        await picker().createSession();
      } on GooglePhotosException catch (e) {
        return e.failure;
      }
      fail('no exception');
    }

    test('no Google Photos account', () async {
      expect(
        await failureOf(_error(400, 'FAILED_PRECONDITION')),
        GooglePhotosFailure.noPhotosAccount,
      );
    });

    test('refused', () async {
      expect(
        await failureOf(_error(403, 'PERMISSION_DENIED')),
        GooglePhotosFailure.notAuthorized,
      );
    });

    test('anything else', () async {
      expect(
        await failureOf(http.Response('oops', 500)),
        GooglePhotosFailure.other,
      );
    });

    test('offline', () async {
      final offline = GooglePhotosPicker(
        MockClient((_) => throw const SocketException('no network')),
      );
      await expectLater(
        offline.createSession(),
        throwsA(
          isA<GooglePhotosException>().having(
            (e) => e.failure,
            'failure',
            GooglePhotosFailure.offline,
          ),
        ),
      );
    });

    test('no token', () async {
      final noToken = GooglePhotosPicker(
        MockClient((_) => throw const GoogleNotAuthorized()),
      );
      await expectLater(
        noToken.session('s1'),
        throwsA(
          isA<GooglePhotosException>().having(
            (e) => e.failure,
            'failure',
            GooglePhotosFailure.notAuthorized,
          ),
        ),
      );
    });
  });

  test('durations', () {
    expect(parseDuration('5s'), const Duration(seconds: 5));
    expect(parseDuration('0s'), Duration.zero);
    expect(parseDuration('soon'), isNull);
    expect(parseDuration(null), isNull);
  });
}
