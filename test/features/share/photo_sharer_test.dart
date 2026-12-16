import 'dart:io';

import 'package:filbert/core/clock/clock.dart';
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

  SystemPhotoSharer sharerWith({
    FolderDialog? dialog,
    ShareFiles? shareFiles,
    RevealFiles? reveal,
  }) => SystemPhotoSharer(
    settings,
    exportsDir: Directory('${temp.path}/exports'),
    clock: FakeClock(DateTime.utc(2026, 12, 16)),
    picturesFolder: '/pics',
    dialog: dialog ?? ({initialDirectory}) async => null,
    shareFiles: shareFiles ?? (_) async {},
    reveal: reveal ?? (_) async {},
  );

  File source(String name, String content) =>
      File('${temp.path}/$name')..writeAsStringSync(content);

  test('saveToFolder writes in order, never over a file, and remembers '
      'the folder', () async {
    final folder = Directory('${temp.path}/out')..createSync();
    File('${folder.path}/Sea 1.jpg').writeAsStringSync('old');
    final sharer = sharerWith();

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
    final sharer = sharerWith(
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

  test('share hands over copies named in order, in a fresh folder', () async {
    final got = <List<File>>[];
    final sharer = sharerWith(shareFiles: (files) async => got.add(files));
    await sharer.share([source('x.jpg', 'A'), source('y.jpg', 'B')], 'Sea');

    final files = got.single;
    expect(
      [for (final f in files) f.uri.pathSegments.last],
      ['Sea 1.jpg', 'Sea 2.jpg'],
    );
    expect([for (final f in files) f.readAsStringSync()], ['A', 'B']);
    expect(files.first.parent.path, startsWith('${temp.path}/exports/share-'));
  });

  test('revealInFinder passes the paths on', () async {
    final got = <List<String>>[];
    final sharer = sharerWith(reveal: (paths) async => got.add(paths));
    await sharer.revealInFinder(['/a/x 1.jpg']);
    expect(got, [
      ['/a/x 1.jpg'],
    ]);
  });
}
