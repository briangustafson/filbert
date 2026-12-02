import '../../projects/domain/project.dart';
import '../../projects/domain/size_presets.dart';

/// Builds the text Ask AI sends (m4-design §4.2): the prompt as edited in
/// the sheet, then a line for each thing included. Pure, so unit-tested.
abstract final class AiPromptComposer {
  /// [text] is the sheet's text box. [photoIsReference]: the photo asked
  /// about is the project's reference, so no second image goes with it;
  /// otherwise [withReference] adds the reference as the second image.
  /// [startNotes] and [size] are left out when null, blank or no size.
  static String compose({
    required String text,
    required bool photoIsReference,
    bool withReference = false,
    String? startNotes,
    ProjectSize? size,
  }) {
    final lines = <String>[
      if (photoIsReference)
        'The image is my reference photo.'
      else if (withReference)
        'The first image is my painting. The second image is the reference '
            'photo.'
      else
        'The image is my painting.',
      ?_sizeLine(size),
      if (startNotes?.trim() case final notes? when notes.isNotEmpty)
        'My notes on this painting: "$notes"',
    ];
    return '${text.trim()}\n\n${lines.join('\n')}';
  }

  static String? _sizeLine(ProjectSize? size) => switch (size) {
    null || NoSize() => null,
    RatioSize() => 'The painting has a ${sizeLabel(size)} ratio.',
    PhysicalSize() => 'The painting is ${sizeLabel(size)}.',
  };
}
