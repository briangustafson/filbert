import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/settings/app_settings.dart';
import '../domain/share_file_names.dart';

part 'photo_sharer.g.dart';

/// Sends rendered photos out of the app (m6-design §4, §5): the share
/// sheet on Android, a folder on the Mac.
abstract interface class PhotoSharer {
  /// The Mac's folder dialog, opening in the last export folder (else
  /// Pictures); null if cancelled.
  Future<String?> chooseFolder();

  /// The share sheet with [files], in order, and no text.
  Future<void> share(List<File> files);

  /// Writes [files] into [folder] as `<projectName> 1.jpg`… in order,
  /// never over an existing file, and remembers [folder]. Returns the
  /// paths written. Throws [FileSystemException] if a file can't be
  /// written.
  Future<List<String>> saveToFolder(
    List<File> files,
    String folder,
    String projectName,
  );

  /// A Finder window on the folder of [paths], with them selected.
  Future<void> revealInFinder(List<String> paths);
}

/// Opens a folder dialog: the folder chosen, or null if cancelled.
typedef FolderDialog = Future<String?> Function({String? initialDirectory});

Future<String?> _fileSelectorFolder({String? initialDirectory}) =>
    getDirectoryPath(
      initialDirectory: initialDirectory,
      confirmButtonText: 'Save Photos Here',
      // The Mac's panel hides New Folder unless asked.
      canCreateDirectories: true,
    );

/// Shows the share sheet with files.
typedef ShareFiles = Future<void> Function(List<File> files);

Future<void> _sharePlus(List<File> files) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [for (final f in files) XFile(f.path, mimeType: 'image/jpeg')],
    ),
  );
}

/// Opens Finder with files selected (the Mac runner's `filbert/finder`
/// channel).
typedef RevealFiles = Future<void> Function(List<String> paths);

const _finder = MethodChannel('filbert/finder');

Future<void> _revealInFinder(List<String> paths) =>
    _finder.invokeMethod<void>('reveal', paths);

/// [PhotoSharer] on `share_plus`, `file_selector` and Finder. The folder is shared
/// with Export's Save to file… (`app_meta.export_folder`).
class SystemPhotoSharer implements PhotoSharer {
  SystemPhotoSharer(
    this._settings, {
    this._dialog = _fileSelectorFolder,
    this._shareFiles = _sharePlus,
    this._reveal = _revealInFinder,
    String? picturesFolder,
  }) : _pictures = picturesFolder ?? _defaultPictures();

  final SettingsStore _settings;
  final FolderDialog _dialog;
  final ShareFiles _shareFiles;
  final RevealFiles _reveal;
  final String? _pictures;

  /// In the sandbox HOME is the app's container, whose Pictures links to
  /// the user's.
  static String? _defaultPictures() {
    final home = Platform.environment['HOME'];
    return home == null ? null : '$home/Pictures';
  }

  @override
  Future<String?> chooseFolder() async =>
      _dialog(initialDirectory: await _settings.exportFolder() ?? _pictures);

  @override
  Future<void> share(List<File> files) => _shareFiles(files);

  @override
  Future<List<String>> saveToFolder(
    List<File> files,
    String folder,
    String projectName,
  ) async {
    final names = shareFileNames(
      projectName,
      files.length,
      exists: (name) => File('$folder/$name').existsSync(),
    );
    final paths = [for (final name in names) '$folder/$name'];
    for (var i = 0; i < files.length; i++) {
      await files[i].copy(paths[i]);
    }
    await _settings.setExportFolder(folder);
    return paths;
  }

  @override
  Future<void> revealInFinder(List<String> paths) => _reveal(paths);
}

@Riverpod(keepAlive: true)
PhotoSharer photoSharer(Ref ref) =>
    SystemPhotoSharer(ref.watch(settingsStoreProvider));
