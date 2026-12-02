// HandoffAiProvider (m4-design §5.1–5.2) with the clipboard and share sheet
// faked, on a real file store in a temp folder.

import 'dart:io';

import 'package:filbert/core/clock/clock.dart';
import 'package:filbert/core/files/file_store.dart';
import 'package:filbert/features/ai/data/handoff_ai_provider.dart';
import 'package:filbert/features/ai/domain/ai_provider.dart';
import 'package:filbert/features/ai/domain/ai_request.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeHandoffPlatform implements AiHandoffPlatform {
  final calls = <String>[];
  List<File> shared = const [];
  String? sharedText;
  List<String> sharedBytes = const [];

  @override
  Future<void> copyText(String text) async => calls.add('copy $text');

  @override
  Future<void> share(List<File> files, String text) async {
    calls.add('share');
    shared = files;
    sharedText = text;
    // Read while the hand-off happens, as the other app would.
    sharedBytes = [for (final f in files) f.readAsStringSync()];
  }
}

void main() {
  late Directory root;
  late LocalFileStore files;
  late FakeClock clock;
  late FakeHandoffPlatform platform;
  late HandoffAiProvider provider;
  late File painting, reference;

  setUp(() {
    root = Directory.systemTemp.createTempSync('handoff');
    files = LocalFileStore(
      supportDir: Directory('${root.path}/support'),
      cacheDir: Directory('${root.path}/cache'),
    );
    clock = FakeClock(DateTime.utc(2026, 12, 2, 12));
    platform = FakeHandoffPlatform();
    provider = HandoffAiProvider(
      files: files,
      clock: clock,
      platform: platform,
    );
    final previews = Directory('${root.path}/previews')..createSync();
    painting = File('${previews.path}/img1-abc.jpg')
      ..writeAsStringSync('painting');
    reference = File('${previews.path}/img2-def.jpg')
      ..writeAsStringSync('reference');
  });
  tearDown(() => root.deleteSync(recursive: true));

  AiRequest request() =>
      AiRequest(text: 'Critique this.', images: [painting, reference]);

  test('offers the share sheet', () {
    expect(provider.targets, [AiTarget.share]);
  });

  test('copies the text, then shares plain-named copies in order', () async {
    await provider.send(request(), target: AiTarget.share);
    expect(platform.calls, ['copy Critique this.', 'share']);
    expect(platform.sharedText, 'Critique this.');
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
    await provider.send(request(), target: AiTarget.share);
    final first = platform.shared;
    clock.advance(const Duration(seconds: 5));
    await provider.send(
      AiRequest(text: 'Again', images: [painting]),
      target: AiTarget.share,
    );
    expect(platform.shared.single.parent.path, isNot(first.first.parent.path));
    expect(first.every((f) => f.existsSync()), isTrue);
  });

  test('hand-offs are cleared with the exports at launch', () async {
    await provider.send(request(), target: AiTarget.share);
    await files.clearExports();
    expect(platform.shared.any((f) => f.existsSync()), isFalse);
  });

  test('a failed share is reported to the sheet', () async {
    final failing = HandoffAiProvider(
      files: files,
      clock: clock,
      platform: _FailingPlatform(),
    );
    await expectLater(
      failing.send(request(), target: AiTarget.share),
      throwsA(isA<StateError>()),
    );
  });
}

class _FailingPlatform extends FakeHandoffPlatform {
  @override
  Future<void> share(List<File> files, String text) async =>
      throw StateError('no share sheet');
}
