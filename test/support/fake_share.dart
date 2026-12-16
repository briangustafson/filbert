import 'dart:io';

import 'package:filbert/features/share/data/photo_sharer.dart';

/// Records what would be shared or saved. [folderToChoose] is the folder
/// dialog's answer (null: cancelled).
class FakePhotoSharer implements PhotoSharer {
  String? folderToChoose = '/tmp/chosen';
  var folderDialogs = 0;
  final shared = <List<File>>[];
  final sharedNames = <String>[];
  final saved = <({List<File> files, String folder, String projectName})>[];
  final revealed = <List<String>>[];
  Object? failNext;

  @override
  Future<String?> chooseFolder() async {
    folderDialogs++;
    return folderToChoose;
  }

  @override
  Future<void> share(List<File> files, String projectName) async {
    _maybeFail();
    shared.add(files);
    sharedNames.add(projectName);
  }

  @override
  Future<List<String>> saveToFolder(
    List<File> files,
    String folder,
    String projectName,
  ) async {
    _maybeFail();
    saved.add((files: files, folder: folder, projectName: projectName));
    return [
      for (var i = 1; i <= files.length; i++) '$folder/$projectName $i.jpg',
    ];
  }

  @override
  Future<void> revealInFinder(List<String> paths) async => revealed.add(paths);

  void _maybeFail() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
  }
}
