import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'gallery_saver.g.dart';

/// Saves files to the device's photo gallery (m2-design §5.5).
abstract interface class GallerySaver {
  /// Whether this platform has a gallery to save to. False on macOS, which
  /// saves to a file instead (m3-design §3.5, T4).
  bool get available;

  /// Saves the JPEG [file] as [fileName]. Throws [GallerySaveException].
  Future<void> save(File file, {required String fileName});
}

enum GallerySaveFailure { permissionDenied, notEnoughSpace, other }

class GallerySaveException implements Exception {
  const GallerySaveException(this.failure, [this.detail]);

  final GallerySaveFailure failure;
  final Object? detail;

  @override
  String toString() => 'GallerySaveException(${failure.name}, $detail)';
}

/// Android: saves into the camera's folder, DCIM/Camera, through the
/// runner's `filbert/gallery` channel (`MainActivity.kt`), so an export
/// shows in Google Photos' timeline and is backed up like a photo the
/// camera took (m2-design §5.5). Android 10 and later need no permission;
/// on 7–9 storage access is asked for (through `gal`) the first time.
class CameraFolderGallerySaver implements GallerySaver {
  const CameraFolderGallerySaver({
    this._channel = const MethodChannel('filbert/gallery'),
    this._ensurePermission = _galPermission,
  });

  final MethodChannel _channel;

  /// Whether saving is allowed, asking if needed.
  final Future<bool> Function() _ensurePermission;

  static Future<bool> _galPermission() async =>
      await Gal.hasPermission() || await Gal.requestPermission();

  @override
  bool get available => true;

  @override
  Future<void> save(File file, {required String fileName}) async {
    if (!await _ensurePermission()) {
      throw const GallerySaveException(GallerySaveFailure.permissionDenied);
    }
    try {
      await _channel.invokeMethod<void>('saveToCamera', {
        'path': file.path,
        'name': fileName,
      });
    } on PlatformException catch (e) {
      throw GallerySaveException(switch (e.code) {
        'permission' => GallerySaveFailure.permissionDenied,
        'no_space' => GallerySaveFailure.notEnoughSpace,
        _ => GallerySaveFailure.other,
      }, e);
    }
  }
}

/// [GallerySaver] with the `gal` package, into a "Filbert" album; for iOS
/// (M7). Not used on Android, where `gal` can only save under Pictures.
class GalGallerySaver implements GallerySaver {
  const GalGallerySaver();

  static const _album = 'Filbert';

  @override
  bool get available => Platform.isIOS;

  @override
  Future<void> save(File file, {required String fileName}) async {
    // The gallery takes the name from the file, so save a copy named so.
    final dir = await Directory.systemTemp.createTemp('gallery');
    try {
      final named = await file.copy('${dir.path}/$fileName');
      if (!await Gal.hasPermission(toAlbum: true) &&
          !await Gal.requestPermission(toAlbum: true)) {
        throw const GallerySaveException(GallerySaveFailure.permissionDenied);
      }
      await Gal.putImage(named.path, album: _album);
    } on GalException catch (e) {
      throw GallerySaveException(switch (e.type) {
        GalExceptionType.permissionDenied =>
          GallerySaveFailure.permissionDenied,
        GalExceptionType.notEnoughSpace => GallerySaveFailure.notEnoughSpace,
        _ => GallerySaveFailure.other,
      }, e);
    } finally {
      await dir.delete(recursive: true);
    }
  }
}

@Riverpod(keepAlive: true)
GallerySaver gallerySaver(Ref ref) => Platform.isAndroid
    ? const CameraFolderGallerySaver()
    : const GalGallerySaver();
