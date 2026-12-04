// HandoffAiProvider (m4-design §5) with the clipboard, share sheet, folder
// dialog and browser faked, on a real file store in a temp folder.

import 'dart:io';

import 'package:filbert/core/clock/clock.dart';
import 'package:filbert/core/files/file_store.dart';
import 'package:filbert/features/ai/data/handoff_ai_provider.dart';
import 'package:filbert/features/ai/domain/ai_provider.dart';
import 'package:filbert/features/ai/domain/ai_request.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_settings.dart';

class FakeHandoffPlatform implements AiHandoffPlatform {
  final calls = <String>[];
  List<File> shared = const [];
  String? sharedText;
  Rect? anchor;
  List<String> sharedBytes = const [];

  List<File> copiedFiles = const [];
  List<String> copiedBytes = const [];

  /// What the folder dialog returns; null is Cancel.
  String? folder;
  String? dialogStartedIn;

  @override
  Future<void> copyText(String text) async => calls.add('copy $text');

  @override
  Future<void> share(List<File> files, String text, {Rect? anchor}) async {
    calls.add('share');
    shared = files;
    sharedText = text;
    this.anchor = anchor;
    // Read while the hand-off happens, as the other app would.
    sharedBytes = [for (final f in files) f.readAsStringSync()];
  }

  @override
  Future<void> copyFiles(List<File> files) async {
    calls.add('copy files');
    copiedFiles = files;
    copiedBytes = [for (final f in files) f.readAsStringSync()];
  }

  @override
  Future<String?> chooseFolder({String? initial}) async {
    calls.add('folder');
    dialogStartedIn = initial;
    return folder;
  }

  @override
  Future<void> openUrl(Uri url) async => calls.add('open $url');
}

void main() {
  late Directory root;
  late LocalFileStore files;
  late FakeClock clock;
  late FakeSettingsStore settings;
  late FakeHandoffPlatform platform;
  late File painting, reference;

  setUp(() {
    root = Directory.systemTemp.createTempSync('handoff');
    files = LocalFileStore(
      supportDir: Directory('${root.path}/support'),
      cacheDir: Directory('${root.path}/cache'),
    );
    clock = FakeClock(DateTime.utc(2026, 12, 2, 12));
    settings = FakeSettingsStore();
    platform = FakeHandoffPlatform();
    final previews = Directory('${root.path}/previews')..createSync();
    painting = File('${previews.path}/img1-abc.jpg')
      ..writeAsStringSync('painting');
    reference = File('${previews.path}/img2-def.jpg')
      ..writeAsStringSync('reference');
  });
  tearDown(() => root.deleteSync(recursive: true));

  HandoffAiProvider provider({
    TargetPlatform os = TargetPlatform.android,
    AiHandoffPlatform? platform_,
  }) => HandoffAiProvider(
    files: files,
    clock: clock,
    settings: settings,
    os: os,
    platform: platform_ ?? platform,
    downloadsFolder: '${root.path}/Downloads',
  );

  AiRequest request() =>
      AiRequest(text: 'Critique this.', images: [painting, reference]);

  List<String> names(Iterable<FileSystemEntity> files) =>
      [for (final f in files) f.uri.pathSegments.last]..sort();

  test('Android offers the share sheet; the Mac adds the browser', () {
    expect(provider().targets, [AiTarget.share]);
    expect(provider(os: TargetPlatform.macOS).targets, [
      AiTarget.share,
      AiTarget.claude,
      AiTarget.chatGpt,
    ]);
  });

  group('share', () {
    test('copies the text, then shares plain-named copies in order', () async {
      const anchor = Rect.fromLTWH(10, 20, 200, 40);
      expect(
        await provider().send(
          request(),
          target: AiTarget.share,
          anchor: anchor,
        ),
        isTrue,
      );
      expect(platform.calls, ['copy Critique this.', 'share']);
      expect(platform.sharedText, 'Critique this.');
      expect(platform.anchor, anchor, reason: "the Mac's menu points here");
      expect(platform.shared.map((f) => f.uri.pathSegments.last), [
        'filbert-1.jpg',
        'filbert-2.jpg',
      ]);
      expect(platform.sharedBytes, ['painting', 'reference']);
      expect(
        platform.shared.every((f) => f.path.startsWith(files.exportsDir.path)),
        isTrue,
      );
      expect(painting.existsSync(), isTrue, reason: 'the cached preview stays');
    });

    test('each send has its own folder; the last one is left alone', () async {
      final p = provider();
      await p.send(request(), target: AiTarget.share);
      final first = platform.shared;
      clock.advance(const Duration(seconds: 5));
      await p.send(
        AiRequest(text: 'Again', images: [painting]),
        target: AiTarget.share,
      );
      expect(
        platform.shared.single.parent.path,
        isNot(first.first.parent.path),
      );
      expect(first.every((f) => f.existsSync()), isTrue);
    });

    test('hand-offs are cleared with the exports at launch', () async {
      await provider().send(request(), target: AiTarget.share);
      await files.clearExports();
      expect(platform.shared.any((f) => f.existsSync()), isFalse);
    });

    test('a failed share is reported to the sheet', () async {
      await expectLater(
        provider(platform_: _FailingPlatform())
            .send(request(), target: AiTarget.share),
        throwsA(isA<StateError>()),
      );
    });
  });

  test(
    'Open Claude: photos on the clipboard, the prompt in the link',
    () async {
      final mac = provider(os: TargetPlatform.macOS);
      const text = 'Critique this & say why?\n\nThe first image is mine.';
      expect(
        await mac.send(
          AiRequest(text: text, images: [painting, reference]),
          target: AiTarget.claude,
        ),
        isTrue,
      );
      expect(platform.calls, [
        'copy files',
        'open ${HandoffAiProvider.claudeUrl(text)}',
      ]);
      final url = HandoffAiProvider.claudeUrl(text);
      expect(url.toString(), startsWith('https://claude.ai/new?q='));
      expect(url.queryParameters['q'], text, reason: 'round-trips intact');
      expect(url.toString(), isNot(contains('+')), reason: 'spaces as %20');
      expect(platform.copiedFiles.map((f) => f.uri.pathSegments.last), [
        'filbert-1.jpg',
        'filbert-2.jpg',
      ]);
      expect(platform.copiedBytes, ['painting', 'reference']);
      expect(
        platform.copiedFiles.every(
          (f) => f.path.startsWith(files.exportsDir.path),
        ),
        isTrue,
        reason: 'cleared at launch',
      );
    },
  );

  group('Open ChatGPT: the folder dialog', () {
    late Directory chosen;

    setUp(() {
      chosen = Directory('${root.path}/Desk')..createSync();
      platform.folder = chosen.path;
    });

    test('saves to the chosen folder, copies, opens the site', () async {
      final mac = provider(os: TargetPlatform.macOS);
      expect(await mac.send(request(), target: AiTarget.chatGpt), isTrue);
      expect(platform.calls, [
        'folder',
        'copy Critique this.',
        'open https://chatgpt.com/',
      ]);
      expect(platform.dialogStartedIn, '${root.path}/Downloads');
      expect(names(chosen.listSync()), ['filbert-1.jpg', 'filbert-2.jpg']);
      expect(
        File('${chosen.path}/filbert-1.jpg').readAsStringSync(),
        'painting',
      );
      expect(settings.aiFolder, chosen.path);

      await mac.send(request(), target: AiTarget.chatGpt);
      expect(platform.dialogStartedIn, chosen.path, reason: 'remembered');
    });

    test("saves over the last hand-off's photos", () async {
      final mac = provider(os: TargetPlatform.macOS);
      await mac.send(request(), target: AiTarget.chatGpt);
      File('${chosen.path}/notes.txt').writeAsStringSync('mine');
      await mac.send(
        AiRequest(text: 'Again', images: [reference]),
        target: AiTarget.chatGpt,
      );
      expect(names(chosen.listSync()), ['filbert-1.jpg', 'notes.txt']);
      expect(
        File('${chosen.path}/filbert-1.jpg').readAsStringSync(),
        'reference',
      );
    });

    test('cancelling the folder dialog does nothing', () async {
      platform.folder = null;
      final mac = provider(os: TargetPlatform.macOS);
      expect(await mac.send(request(), target: AiTarget.chatGpt), isFalse);
      expect(platform.calls, ['folder']);
      expect(settings.aiFolder, isNull);
      expect(chosen.listSync(), isEmpty);
    });
  });
}

class _FailingPlatform extends FakeHandoffPlatform {
  @override
  Future<void> share(List<File> files, String text, {Rect? anchor}) async =>
      throw StateError('no share sheet');
}
