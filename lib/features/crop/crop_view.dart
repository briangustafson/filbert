import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/imaging/edits.dart';

/// What the crop canvases show (m1-design §3.7): the photo, the crop, and
/// [room] around them, so the crop can be dragged past the photo's edges.
/// Coordinates are normalized to the photo as displayed (0–1 across it).
///
/// The region is held while a drag is under way (the finger and the handle
/// would drift apart otherwise) and follows the crop when it ends.
abstract final class CropView {
  /// Room around the photo and the crop, as a fraction of the photo's size.
  static const room = 0.1;

  /// Gray shown where the crop is outside the photo, as renders fill it.
  static const outsideFill = Color.fromARGB(
    255,
    CropEdit.outsideFill,
    CropEdit.outsideFill,
    CropEdit.outsideFill,
  );

  /// How long the view takes to follow the crop.
  static const follow = Duration(milliseconds: 200);

  /// The region to show for a crop whose bounds are [crop]: the photo and
  /// the crop, plus [room], but never past the limit.
  static Rect region(Rect crop) {
    const limit = CropEdit.maxOutside;
    return const Rect.fromLTRB(0, 0, 1, 1)
        .expandToInclude(crop)
        .inflate(room)
        .intersect(const Rect.fromLTRB(-limit, -limit, 1 + limit, 1 + limit));
  }
}

/// [CropView.region] laid out in a canvas of [size]: the photo
/// ([photoWidth] × [photoHeight] as displayed) is scaled so the region fits
/// within [margin] of the edges, and the region is centred.
class CropLayout {
  factory CropLayout({
    required Size size,
    required double margin,
    required double photoWidth,
    required double photoHeight,
    required Rect region,
  }) {
    final scale = math.min(
      (size.width - 2 * margin) / (region.width * photoWidth),
      (size.height - 2 * margin) / (region.height * photoHeight),
    );
    final photoSize = Size(photoWidth * scale, photoHeight * scale);
    final topLeft =
        size.center(Offset.zero) -
        Offset(
          region.center.dx * photoSize.width,
          region.center.dy * photoSize.height,
        );
    return CropLayout._(scale, topLeft & photoSize);
  }

  CropLayout._(this.scale, this.photo);

  /// Screen pixels per photo pixel.
  final double scale;

  /// The (unstraightened) photo on screen.
  final Rect photo;

  /// A normalized point on screen.
  Offset toScreen(double x, double y) =>
      photo.topLeft + Offset(x * photo.width, y * photo.height);
}
