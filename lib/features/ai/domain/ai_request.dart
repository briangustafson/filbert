import 'dart:io';

import 'package:flutter/foundation.dart';

/// What Ask AI hands off (m4-design §6): the composed text and the images,
/// in order (the photo asked about first, then the reference).
@immutable
class AiRequest {
  AiRequest({required this.text, required List<File> images})
    : images = List.unmodifiable(images);

  final String text;
  final List<File> images;

  @override
  String toString() =>
      'AiRequest(${images.length} images, ${text.length} chars)';
}
