import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../photos/data/image_providers.dart';
import '../domain/share_selection.dart';

part 'select_mode.g.dart';

/// How this platform sends picked photos (m6-design §2): the share sheet
/// on Android (and iOS, M9), a folder on the Mac; null where Share photos
/// isn't offered yet (web, M10).
enum ShareKind {
  share('Share photos…', 'Share'),
  folder('Save photos to folder…', 'Save…');

  const ShareKind(this.menuLabel, this.actionLabel);

  /// The project menu's item.
  final String menuLabel;

  /// Select mode's action button.
  final String actionLabel;

  static ShareKind? get current {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => ShareKind.share,
      TargetPlatform.macOS => ShareKind.folder,
      _ => null,
    };
  }
}

/// Select mode on a project's photos (m6-design §3): null when off, else
/// the ticked photos in order. Lives while the project screen watches it,
/// so leaving the screen ends it. A deleted photo drops out.
@riverpod
class ShareSelectMode extends _$ShareSelectMode {
  @override
  ShareSelection? build(String projectId) {
    ref.listen(projectImagesProvider(projectId), (_, images) {
      final live = images.value;
      final selection = state;
      if (live == null || selection == null) return;
      state = selection.retainOnly(live.map((i) => i.id));
    });
    return null;
  }

  void start() => state = const ShareSelection();

  void end() => state = null;

  /// Ticks or unticks [imageId]; ignored when select mode is off or the
  /// photos are being prepared.
  void toggle(String imageId) {
    final selection = state;
    if (selection == null) return;
    if (ref.read(photoSendProgressProvider(projectId)) != null) return;
    state = selection.toggle(imageId);
  }
}

/// How far preparing the picked photos has got (m6-design §4.3): photos
/// [done] of [total]; null when not preparing.
typedef SendProgress = ({int done, int total});

/// The progress of sending a project's picked photos, shown under select
/// mode's app bar. Lives while the project screen watches it.
@riverpod
class PhotoSendProgress extends _$PhotoSendProgress {
  @override
  SendProgress? build(String projectId) => null;

  /// Ignored once the screen has gone.
  void set(SendProgress? progress) {
    if (ref.mounted) state = progress;
  }
}

/// "Preparing photos… 2 of 5" and a bar, under select mode's app bar.
class SendProgressBar extends StatelessWidget implements PreferredSizeWidget {
  const SendProgressBar({super.key, required this.progress});

  final SendProgress progress;

  @override
  Size get preferredSize => const Size.fromHeight(36);

  @override
  Widget build(BuildContext context) {
    final current = (progress.done + 1).clamp(1, progress.total);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            progress.total == 1
                ? 'Preparing photo…'
                : 'Preparing photos… $current of ${progress.total}',
            key: const ValueKey('share-progress'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: progress.done / progress.total),
        ],
      ),
    );
  }
}

/// The tick circle on a photo in select mode (m6-design §3.2): empty when
/// not ticked, else filled with the photo's [number].
class ShareTick extends StatelessWidget {
  const ShareTick({super.key, required this.number});

  final int? number;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final n = number;
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: n == null
            ? colors.surface.withValues(alpha: 0.6)
            : colors.primary,
        border: Border.all(
          color: n == null ? colors.onSurface : colors.onPrimary,
          width: 2,
        ),
      ),
      child: n == null
          ? null
          : Text(
              '$n',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colors.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }
}

/// A ticked photo's tint, over its thumbnail.
class ShareTint extends StatelessWidget {
  const ShareTint({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ColoredBox(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
    ),
  );
}
