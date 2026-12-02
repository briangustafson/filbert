import 'dart:io';

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/clock/clock.dart';
import '../../../core/files/file_store.dart';
import '../domain/ai_provider.dart';
import '../domain/ai_request.dart';

/// The platform calls a hand-off makes (m4-design §5), behind an interface
/// so tests can fake them.
abstract interface class AiHandoffPlatform {
  Future<void> copyText(String text);

  /// The system share sheet (Android) or share menu (Mac) with [files], in
  /// order, and [text].
  Future<void> share(List<File> files, String text);
}

/// [AiHandoffPlatform] on the clipboard and `share_plus`.
class SharePlusHandoffPlatform implements AiHandoffPlatform {
  const SharePlusHandoffPlatform();

  @override
  Future<void> copyText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<void> share(List<File> files, String text) => SharePlus.instance.share(
    ShareParams(
      text: text,
      files: [for (final f in files) XFile(f.path, mimeType: 'image/jpeg')],
    ),
  );
}

/// Hands an [AiRequest] to another app (m4-design §5.1–5.2): the images
/// copied as `filbert-1.jpg`, `filbert-2.jpg`… so the app sees plain names,
/// the text on the clipboard, then the share sheet.
///
/// Each send gets its own folder under [FileStore.exportsDir], so an app
/// still reading the last one isn't disturbed; they're cleared with the
/// exports at the next launch.
class HandoffAiProvider implements AiProvider {
  HandoffAiProvider({
    required this._files,
    required this._clock,
    this._platform = const SharePlusHandoffPlatform(),
  });

  final FileStore _files;
  final Clock _clock;
  final AiHandoffPlatform _platform;

  @override
  List<AiTarget> get targets => const [AiTarget.share];

  @override
  Future<void> send(AiRequest request, {required AiTarget target}) async {
    final images = await _copy(request.images);
    await _platform.copyText(request.text);
    switch (target) {
      case AiTarget.share:
        await _platform.share(images, request.text);
      case AiTarget.claude || AiTarget.chatGpt:
        throw UnsupportedError('${target.name} comes with the Mac (T6)');
    }
  }

  Future<List<File>> _copy(List<File> images) async {
    final dir = Directory(
      '${_files.exportsDir.path}/ai-${_clock.now().microsecondsSinceEpoch}',
    );
    await dir.create(recursive: true);
    return [
      for (final (i, image) in images.indexed)
        await image.copy('${dir.path}/filbert-${i + 1}.jpg'),
    ];
  }
}
