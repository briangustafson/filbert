import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/google_auth_client.dart';
import '../../../core/imaging/image_origin.dart';
import 'google_photos_picker.dart';
import 'photo_source.dart';

part 'google_photos_import.g.dart';

/// Where picking from Google Photos stands (m3-design §9).
sealed class GooglePhotosProgress {
  const GooglePhotosProgress();
}

/// The user is choosing in the browser, at [pickerUri].
class GooglePhotosWaiting extends GooglePhotosProgress {
  const GooglePhotosWaiting(this.pickerUri);

  final Uri pickerUri;
}

/// Downloading the picked photos.
class GooglePhotosDownloading extends GooglePhotosProgress {
  const GooglePhotosDownloading(this.done, this.total);

  final int done;
  final int total;
}

/// The downloaded [photos], ready to import (temporary files), and how many
/// picked items were [skipped] (videos).
class GooglePhotosDone extends GooglePhotosProgress {
  const GooglePhotosDone(this.photos, {this.skipped = 0});

  final List<PickedPhoto> photos;
  final int skipped;
}

/// Picks photos in Google Photos through the Picker API (macOS only,
/// m3-design §9): sign in, open the picker in the browser, wait for the
/// user, download what they picked.
class GooglePhotosImport {
  GooglePhotosImport({
    required this._auth,
    required this._picker,
    required this._openUrl,
    required this._tempDir,
    this._wait = Future<void>.delayed,
  });

  final AuthService _auth;
  final GooglePhotosPicker _picker;
  final Future<bool> Function(Uri) _openUrl;
  final Future<Directory> Function() _tempDir;
  final Future<void> Function(Duration) _wait;

  static const _defaultPoll = Duration(seconds: 5);
  static const _defaultTimeout = Duration(minutes: 30);

  /// Signs in if needed and asks for Google Photos access. False if the
  /// user cancels or declines. Throws [AuthFailed].
  Future<bool> connect() async {
    try {
      await _auth.restore() ?? await _auth.signIn(scope: photosPickerScope);
    } on AuthCancelled {
      return false;
    }
    return _auth.authorize(photosPickerScope);
  }

  /// Opens Google's picker in the browser again (the user closed it).
  Future<void> reopen(Uri pickerUri) => _openUrl(pickerUri);

  /// Opens the picker ([single] allows one photo) and reports progress,
  /// ending with [GooglePhotosDone]. Cancelling the subscription stops it
  /// (after the current request), deletes the session and any downloads.
  /// Errors are [GooglePhotosException]s.
  Stream<GooglePhotosProgress> pick({bool single = false}) async* {
    final session = await _picker.createSession(maxItems: single ? 1 : null);
    final downloaded = <File>[];
    var done = false;
    try {
      // Closes the browser tab when the user is done (Picker API).
      final uri = Uri.parse('${session.pickerUri}/autoclose');
      await _openUrl(uri);
      yield GooglePhotosWaiting(uri);

      var current = session;
      var left = session.timeoutIn ?? _defaultTimeout;
      while (!current.mediaItemsSet) {
        if (left <= Duration.zero) {
          throw const GooglePhotosException(GooglePhotosFailure.timedOut);
        }
        final interval = current.pollInterval ?? _defaultPoll;
        await _wait(interval);
        current = await _picker.session(session.id);
        left = current.mediaItemsSet
            ? left
            : current.timeoutIn ?? left - interval;
      }

      final items = await _picker.mediaItems(session.id);
      final photos = items.where((i) => i.isPhoto).toList();
      final dir = await _tempDir();
      await dir.create(recursive: true);
      final picked = <PickedPhoto>[];
      yield GooglePhotosDownloading(0, photos.length);
      for (final (i, item) in photos.indexed) {
        final file = File('${dir.path}/${const Uuid().v4()}${_ext(item)}');
        downloaded.add(file);
        await _picker.download(item, file);
        picked.add(
          PickedPhoto(
            path: file.path,
            origin: ImageOrigin.googlePhotos,
            capturedAt: item.createTime,
          ),
        );
        yield GooglePhotosDownloading(i + 1, photos.length);
      }
      done = true;
      yield GooglePhotosDone(picked, skipped: items.length - photos.length);
    } finally {
      unawaited(_picker.deleteSession(session.id));
      // Import deletes the files it takes; anything else is left over.
      if (!done) {
        for (final file in downloaded) {
          try {
            if (await file.exists()) await file.delete();
          } on FileSystemException catch (e) {
            debugPrint('Deleting a download failed: $e');
          }
        }
      }
    }
  }

  /// The file's extension, from its name or else its type.
  static String _ext(PickedMediaItem item) {
    final dot = item.filename.lastIndexOf('.');
    if (dot > 0 && dot < item.filename.length - 1) {
      return item.filename.substring(dot).toLowerCase();
    }
    return switch (item.mimeType) {
      'image/png' => '.png',
      'image/heic' || 'image/heif' => '.heic',
      'image/webp' => '.webp',
      _ => '.jpg',
    };
  }
}

@Riverpod(keepAlive: true)
GooglePhotosImport googlePhotosImport(Ref ref) {
  final auth = ref.watch(authServiceProvider);
  final client = GoogleAuthClient(auth, scope: photosPickerScope);
  ref.onDispose(client.close);
  return GooglePhotosImport(
    auth: auth,
    picker: GooglePhotosPicker(client),
    openUrl: (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
    tempDir: () async =>
        Directory('${(await getTemporaryDirectory()).path}/google-photos'),
  );
}

/// Whether Add photos offers Google Photos: on the Mac only (m3-design §9;
/// Android's own picker already lists Google Photos).
@Riverpod(keepAlive: true)
bool googlePhotosAvailable(Ref ref) =>
    defaultTargetPlatform == TargetPlatform.macOS;
