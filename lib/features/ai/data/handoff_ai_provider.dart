import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/clock/clock.dart';
import '../../../core/files/file_store.dart';
import '../../../core/settings/app_settings.dart';
import '../domain/ai_provider.dart';
import '../domain/ai_request.dart';

/// The platform calls a hand-off makes (m4-design §5), behind an interface
/// so tests can fake them.
abstract interface class AiHandoffPlatform {
  Future<void> copyText(String text);

  /// [files], in order, on the clipboard, so one paste in the browser
  /// attaches them all (Mac).
  Future<void> copyFiles(List<File> files);

  /// The system share sheet (Android) or share menu (Mac) with [files], in
  /// order, and [text]. The Mac's menu points at [anchor].
  Future<void> share(List<File> files, String text, {Rect? anchor});

  /// A folder dialog starting in [initial]; the chosen path, or null if
  /// cancelled.
  Future<String?> chooseFolder({String? initial});

  /// Opens [url] in the browser.
  Future<void> openUrl(Uri url);
}

/// [AiHandoffPlatform] on the clipboard, the Mac runner's
/// `filbert/clipboard` channel, `share_plus`, `file_selector` and
/// `url_launcher`.
class SystemHandoffPlatform implements AiHandoffPlatform {
  const SystemHandoffPlatform();

  static const _clipboard = MethodChannel('filbert/clipboard');

  @override
  Future<void> copyText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<void> copyFiles(List<File> files) async {
    final copied = await _clipboard.invokeMethod<bool>('copyFiles', [
      for (final f in files) f.path,
    ]);
    if (copied != true) throw StateError('Could not copy the photos');
  }

  @override
  Future<void> share(List<File> files, String text, {Rect? anchor}) =>
      SharePlus.instance.share(
        ShareParams(
          text: text,
          files: [for (final f in files) XFile(f.path, mimeType: 'image/jpeg')],
          sharePositionOrigin: anchor,
        ),
      );

  @override
  Future<String?> chooseFolder({String? initial}) => getDirectoryPath(
    initialDirectory: initial,
    confirmButtonText: 'Save Photos Here',
    // The Mac's panel hides New Folder unless asked.
    canCreateDirectories: true,
  );

  @override
  Future<void> openUrl(Uri url) async {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw StateError('Could not open $url');
    }
  }
}

/// Hands an [AiRequest] to another app (m4-design §5). The images are
/// copied as `filbert-1.jpg`, `filbert-2.jpg`… so the app sees plain names.
///
/// - **Share…:** the text on the clipboard, then the share sheet or menu.
/// - **Open Claude** (Mac): the images on the clipboard, and claude.ai
///   opened with the text filled in (`?q=`), so one paste adds the photos.
/// - **Open ChatGPT** (Mac): its link sends at once, before the photos
///   could be added, so the images go to a folder the user picks (over the
///   last hand-off's) and the text to the clipboard.
///
/// Otherwise each send gets its own folder under [FileStore.exportsDir], so
/// an app still reading the last one isn't disturbed; they're cleared with
/// the exports at the next launch.
class HandoffAiProvider implements AiProvider {
  HandoffAiProvider({
    required this._files,
    required this._clock,
    required this._settings,
    TargetPlatform? os,
    this._platform = const SystemHandoffPlatform(),
    String? downloadsFolder,
  }) : _os = os ?? defaultTargetPlatform,
       _downloads = downloadsFolder ?? _defaultDownloads();

  final FileStore _files;
  final Clock _clock;
  final SettingsStore _settings;
  final TargetPlatform _os;
  final AiHandoffPlatform _platform;
  final String? _downloads;

  /// In the sandbox HOME is the app's container, whose Downloads links to
  /// the user's.
  static String? _defaultDownloads() {
    final home = Platform.environment['HOME'];
    return home == null ? null : '$home/Downloads';
  }

  /// claude.ai's new chat with [text] waiting in the box, not sent.
  static Uri claudeUrl(String text) =>
      Uri.parse('https://claude.ai/new?q=${Uri.encodeComponent(text)}');

  static final chatGptUrl = Uri.parse('https://chatgpt.com/');

  @override
  List<AiTarget> get targets => _os == TargetPlatform.macOS
      ? const [AiTarget.share, AiTarget.claude, AiTarget.chatGpt]
      : const [AiTarget.share];

  @override
  Future<bool> send(
    AiRequest request, {
    required AiTarget target,
    Rect? anchor,
  }) async {
    switch (target) {
      case AiTarget.share:
        final images = await _copy(request.images, await _sendFolder());
        await _platform.copyText(request.text);
        await _platform.share(images, request.text, anchor: anchor);
      case AiTarget.claude:
        final images = await _copy(request.images, await _sendFolder());
        await _platform.copyFiles(images);
        await _platform.openUrl(claudeUrl(request.text));
      case AiTarget.chatGpt:
        final folder = await _platform.chooseFolder(
          initial: await _settings.aiHandoffFolder() ?? _downloads,
        );
        if (folder == null) return false;
        await _copy(request.images, Directory(folder));
        await _settings.setAiHandoffFolder(folder);
        await _platform.copyText(request.text);
        await _platform.openUrl(chatGptUrl);
    }
    return true;
  }

  Future<Directory> _sendFolder() => Directory(
    '${_files.exportsDir.path}/ai-${_clock.now().microsecondsSinceEpoch}',
  ).create(recursive: true);

  /// Copies [images] into [dir] as `filbert-N.jpg`, and removes the higher
  /// numbers a bigger earlier hand-off left there, so an old reference
  /// isn't mistaken for this one's.
  Future<List<File>> _copy(List<File> images, Directory dir) async {
    final copies = [
      for (final (i, image) in images.indexed)
        await image.copy('${dir.path}/filbert-${i + 1}.jpg'),
    ];
    for (var n = images.length + 1; ; n++) {
      final stale = File('${dir.path}/filbert-$n.jpg');
      if (!await stale.exists()) break;
      await stale.delete();
    }
    return copies;
  }
}
