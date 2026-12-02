import 'package:filbert/features/ai/domain/ai_prompt_composer.dart';
import 'package:filbert/features/projects/domain/project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const prompt = 'How is it going?';

  group('images', () {
    test('the painting alone', () {
      expect(
        AiPromptComposer.compose(text: prompt, photoIsReference: false),
        'How is it going?\n\nThe image is my painting.',
      );
    });

    test('the painting, then the reference', () {
      expect(
        AiPromptComposer.compose(
          text: prompt,
          photoIsReference: false,
          withReference: true,
        ),
        'How is it going?\n\n'
        'The first image is my painting. The second image is the reference '
        'photo.',
      );
    });

    test('asking about the reference itself: one image, named so', () {
      for (final withReference in [false, true]) {
        expect(
          AiPromptComposer.compose(
            text: prompt,
            photoIsReference: true,
            withReference: withReference,
          ),
          'How is it going?\n\nThe image is my reference photo.',
        );
      }
    });
  });

  group('size', () {
    test('a physical size', () {
      expect(
        AiPromptComposer.compose(
          text: prompt,
          photoIsReference: false,
          size: const PhysicalSize(16, 20, LengthUnit.inches),
        ),
        endsWith('\nThe painting is 16 × 20 in.'),
      );
      expect(
        AiPromptComposer.compose(
          text: prompt,
          photoIsReference: false,
          size: const PhysicalSize(50, 70.5, LengthUnit.centimeters),
        ),
        endsWith('\nThe painting is 50 × 70.5 cm.'),
      );
    });

    test('a ratio', () {
      expect(
        AiPromptComposer.compose(
          text: prompt,
          photoIsReference: false,
          size: const RatioSize(4, 5),
        ),
        endsWith('\nThe painting has a 4:5 ratio.'),
      );
    });

    test('no size, or none given: no line', () {
      for (final size in [null, const NoSize()]) {
        expect(
          AiPromptComposer.compose(
            text: prompt,
            photoIsReference: false,
            size: size,
          ),
          'How is it going?\n\nThe image is my painting.',
        );
      }
    });
  });

  group('start notes', () {
    test('quoted, trimmed, line breaks kept', () {
      expect(
        AiPromptComposer.compose(
          text: prompt,
          photoIsReference: false,
          startNotes: '  Loose brushwork.\nWarm light.  ',
        ),
        endsWith(
          '\nMy notes on this painting: "Loose brushwork.\nWarm light."',
        ),
      );
    });

    test('blank or none: no line', () {
      for (final notes in [null, '', '  \n ']) {
        expect(
          AiPromptComposer.compose(
            text: prompt,
            photoIsReference: false,
            startNotes: notes,
          ),
          'How is it going?\n\nThe image is my painting.',
        );
      }
    });
  });

  test('everything, in order; the prompt trimmed', () {
    expect(
      AiPromptComposer.compose(
        text: '\n  How is it going?  \n',
        photoIsReference: false,
        withReference: true,
        startNotes: 'Loose brushwork.',
        size: const RatioSize(4, 5),
      ),
      'How is it going?\n\n'
      'The first image is my painting. The second image is the reference '
      'photo.\n'
      'The painting has a 4:5 ratio.\n'
      'My notes on this painting: "Loose brushwork."',
    );
  });
}
