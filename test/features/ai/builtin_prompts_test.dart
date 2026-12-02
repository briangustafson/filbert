import 'package:filbert/features/ai/domain/builtin_prompts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('six built-ins with unique, stable ids', () {
    expect(builtInPrompts, hasLength(6));
    final ids = {for (final p in builtInPrompts) p.id};
    expect(ids, hasLength(builtInPrompts.length));
    expect(ids.every((id) => id.startsWith('builtin:')), isTrue);
  });

  test('all built in, with a title and text', () {
    for (final p in builtInPrompts) {
      expect(p.builtIn, isTrue, reason: p.id);
      expect(p.title.trim(), isNotEmpty, reason: p.id);
      expect(p.text.trim(), isNotEmpty, reason: p.id);
    }
  });

  test('the ones that compare say so', () {
    expect(
      [
        for (final p in builtInPrompts)
          if (p.comparesWithReference) p.id,
      ],
      ['builtin:values', 'builtin:drawing', 'builtin:color'],
    );
  });
}
