import 'dart:io';

import 'package:filbert/features/share/data/photo_sharer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_settings.dart';

void main() {
  late Directory temp;
  late FakeSettingsStore settings;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('share_test');
    settings = FakeSettingsStore();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  File source(String name, String content) =>
      File('${temp.path}/$name')..writeAsStringSync(content);

  test('saveToFolder writes in order, never over a file, and remembers '
      'the folder', () async {
    final folder = Directory('${temp.path}/out')..createSync();
    File('${folder.path}/Sea 1.jpg').writeAsStringSync('old');
    final sharer = SystemPhotoSharer(settings, picturesFolder: '/pics');

    final paths = await sharer.saveToFolder(
      [source('a.jpg', 'A'), source('b.jpg', 'B')],
      folder.path,
      'Sea',
    );
    expect(paths, ['${folder.path}/Sea 1 (2).jpg', '${folder.path}/Sea 2.jpg']);

    String read(String name) => File('${folder.path}/$name').readAsStringSync();
    expect(read('Sea 1.jpg'), 'old');
    expect(read('Sea 1 (2).jpg'), 'A');
    expect(read('Sea 2.jpg'), 'B');
    expect(settings.folder, folder.path);
  });

  test('chooseFolder opens in the last folder, else Pictures', () async {
    final asked = <String?>[];
    final sharer = SystemPhotoSharer(
      settings,
      picturesFolder: '/pics',
      dialog: ({initialDirectory}) async {
        asked.add(initialDirectory);
        return null;
      },
    );
    expect(await sharer.chooseFolder(), isNull);
    settings.folder = '/last';
    await sharer.chooseFolder();
    expect(asked, ['/pics', '/last']);
  });

  test('share hands over the files in order', () async {
    final got = <List<File>>[];
    final sharer = SystemPhotoSharer(
      settings,
      shareFiles: (files) async => got.add(files),
    );
    final files = [source('a.jpg', 'A'), source('b.jpg', 'B')];
    await sharer.share(files);
    expect(got, [files]);
  });

  test('revealInFinder passes the paths on', () async {
    final got = <List<String>>[];
    final sharer = SystemPhotoSharer(
      settings,
      reveal: (paths) async => got.add(paths),
    );
    await sharer.revealInFinder(['/a/x 1.jpg']);
    expect(got, [
      ['/a/x 1.jpg'],
    ]);
  });
}
