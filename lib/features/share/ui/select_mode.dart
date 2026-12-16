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

  /// Ticks or unticks [imageId]; ignored when select mode is off.
  void toggle(String imageId) {
    final selection = state;
    if (selection != null) state = selection.toggle(imageId);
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
