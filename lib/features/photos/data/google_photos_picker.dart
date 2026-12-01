import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/auth/google_auth_client.dart';

/// Why Google Photos couldn't be used.
enum GooglePhotosFailure {
  /// No connection, or Google didn't answer.
  offline,

  /// No token, or Google refused it.
  notAuthorized,

  /// The account has no Google Photos.
  noPhotosAccount,

  /// The picking session ran out of time (Google's limit).
  timedOut,
  other,
}

class GooglePhotosException implements Exception {
  const GooglePhotosException(this.failure, [this.detail = '']);

  final GooglePhotosFailure failure;
  final String detail;

  @override
  String toString() => 'GooglePhotosException(${failure.name}: $detail)';
}

/// A Photos Picker session (m3-design §9).
@immutable
class PickerSession {
  const PickerSession({
    required this.id,
    required this.pickerUri,
    required this.mediaItemsSet,
    this.pollInterval,
    this.timeoutIn,
  });

  factory PickerSession.fromJson(Map<String, Object?> json) {
    final polling = json['pollingConfig'];
    final config = polling is Map ? polling : const {};
    return PickerSession(
      id: json['id']! as String,
      pickerUri: json['pickerUri'] as String? ?? '',
      mediaItemsSet: json['mediaItemsSet'] == true,
      pollInterval: parseDuration(config['pollInterval']),
      timeoutIn: parseDuration(config['timeoutIn']),
    );
  }

  final String id;

  /// Where the user picks, in the browser.
  final String pickerUri;

  /// The user finished picking.
  final bool mediaItemsSet;

  /// How often to ask; only while [mediaItemsSet] is false.
  final Duration? pollInterval;

  /// How much longer to ask; zero means stop.
  final Duration? timeoutIn;
}

/// A photo or video the user picked.
@immutable
class PickedMediaItem {
  const PickedMediaItem({
    required this.id,
    required this.isPhoto,
    required this.baseUrl,
    required this.mimeType,
    required this.filename,
    this.createTime,
  });

  factory PickedMediaItem.fromJson(Map<String, Object?> json) {
    final file = json['mediaFile'];
    final media = file is Map ? file : const {};
    return PickedMediaItem(
      id: json['id']! as String,
      isPhoto: json['type'] == 'PHOTO',
      baseUrl: media['baseUrl'] as String? ?? '',
      mimeType: media['mimeType'] as String? ?? '',
      filename: media['filename'] as String? ?? '',
      createTime: DateTime.tryParse(json['createTime'] as String? ?? ''),
    );
  }

  final String id;
  final bool isPhoto;
  final String baseUrl;
  final String mimeType;
  final String filename;

  /// When it was taken (not uploaded).
  final DateTime? createTime;
}

/// A protobuf duration ("3.5s"), or null.
Duration? parseDuration(Object? value) {
  if (value is! String || !value.endsWith('s')) return null;
  final seconds = double.tryParse(value.substring(0, value.length - 1));
  return seconds == null
      ? null
      : Duration(
          microseconds: (seconds * Duration.microsecondsPerSecond).round(),
        );
}

/// The Google Photos Picker API over [_client], which adds the token
/// ([GoogleAuthClient]). Failures are [GooglePhotosException]s.
class GooglePhotosPicker {
  GooglePhotosPicker(this._client);

  final http.Client _client;

  static final _api = Uri.parse('https://photospicker.googleapis.com/v1/');

  /// A new session; [maxItems] limits how many the user can pick.
  Future<PickerSession> createSession({int? maxItems}) async {
    final json = await _json(
      () => _client.post(
        _api.resolve('sessions'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          if (maxItems != null) 'pickingConfig': {'maxItemCount': '$maxItems'},
        }),
      ),
    );
    return PickerSession.fromJson(json);
  }

  Future<PickerSession> session(String id) async => PickerSession.fromJson(
    await _json(() => _client.get(_api.resolve('sessions/$id'))),
  );

  /// Everything picked in session [sessionId], page by page.
  Future<List<PickedMediaItem>> mediaItems(String sessionId) async {
    final items = <PickedMediaItem>[];
    String? pageToken;
    do {
      final json = await _json(
        () => _client.get(
          _api
              .resolve('mediaItems')
              .replace(
                queryParameters: {
                  'sessionId': sessionId,
                  'pageSize': '100',
                  'pageToken': ?pageToken,
                },
              ),
        ),
      );
      for (final item in json['mediaItems'] as List? ?? const []) {
        items.add(PickedMediaItem.fromJson(item as Map<String, Object?>));
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return items;
  }

  /// Downloads [item]'s original, with its metadata apart from location
  /// (`=d`), to [to].
  Future<void> download(PickedMediaItem item, File to) async {
    final request = http.Request('GET', Uri.parse('${item.baseUrl}=d'));
    final response = await _guard(() => _client.send(request));
    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      throw _failure(response.statusCode, body);
    }
    final sink = to.openWrite();
    try {
      await _guard(() => response.stream.pipe(sink));
    } on Object {
      if (await to.exists()) await to.delete();
      rethrow;
    }
  }

  /// Best effort: Google asks apps to delete sessions when done.
  Future<void> deleteSession(String id) async {
    try {
      await _client.delete(_api.resolve('sessions/$id'));
    } on Object catch (e) {
      debugPrint('Deleting the Photos session failed: $e');
    }
  }

  Future<Map<String, Object?>> _json(
    Future<http.Response> Function() send,
  ) async {
    final response = await _guard(send);
    if (response.statusCode != 200) {
      throw _failure(response.statusCode, response.body);
    }
    return jsonDecode(response.body) as Map<String, Object?>;
  }

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on GoogleNotAuthorized {
      throw const GooglePhotosException(GooglePhotosFailure.notAuthorized);
    } on SocketException catch (e) {
      throw GooglePhotosException(GooglePhotosFailure.offline, '$e');
    } on http.ClientException catch (e) {
      throw GooglePhotosException(GooglePhotosFailure.offline, '$e');
    } on TimeoutException catch (e) {
      throw GooglePhotosException(GooglePhotosFailure.offline, '$e');
    }
  }

  static GooglePhotosException _failure(int status, String body) {
    String? reason;
    try {
      final error = (jsonDecode(body) as Map)['error'];
      reason = error is Map ? error['status'] as String? : null;
    } on Object {
      // Not Google's JSON error.
    }
    final failure = switch ((status, reason)) {
      (401 || 403, _) => GooglePhotosFailure.notAuthorized,
      (_, 'FAILED_PRECONDITION') => GooglePhotosFailure.noPhotosAccount,
      _ => GooglePhotosFailure.other,
    };
    return GooglePhotosException(failure, '$status $reason');
  }
}
