import 'package:filbert/features/export/domain/gallery_file_name.dart';
import 'package:filbert/features/share/domain/share_file_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('numbered in order', () {
    expect(shareFileNames('Harbor at dusk', 3), [
      'Harbor at dusk 1.jpg',
      'Harbor at dusk 2.jpg',
      'Harbor at dusk 3.jpg',
    ]);
  });

  test('the name is cleaned as Export cleans it', () {
    expect(shareFileNames(' a/b:c ', 1), ['abc 1.jpg']);
    expect(shareFileNames('...', 1), ['Filbert 1.jpg']);
    expect(safeFileStem('  Still   life '), 'Still life');
  });

  test('an existing name gets (2), (3)…; nothing is overwritten', () {
    final existing = {'Sea 1.jpg', 'Sea 1 (2).jpg', 'Sea 3.jpg'};
    expect(shareFileNames('Sea', 3, exists: existing.contains), [
      'Sea 1 (3).jpg',
      'Sea 2.jpg',
      'Sea 3 (2).jpg',
    ]);
  });
}
