import 'package:filbert/features/share/domain/share_selection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ticks in order and numbers from 1', () {
    final s = const ShareSelection().toggle('c').toggle('a').toggle('b');
    expect(s.ids, ['c', 'a', 'b']);
    expect(s.numberOf('c'), 1);
    expect(s.numberOf('b'), 3);
    expect(s.numberOf('x'), isNull);
    expect(s.length, 3);
  });

  test('unticking closes the gap', () {
    final s = const ShareSelection(['a', 'b', 'c']).toggle('a');
    expect(s.ids, ['b', 'c']);
    expect(s.numberOf('b'), 1);
    expect(s.toggle('a').ids, ['b', 'c', 'a'], reason: 'ticked again: last');
  });

  test('retainOnly drops deleted photos and keeps the order', () {
    const s = ShareSelection(['a', 'b', 'c']);
    expect(s.retainOnly(['c', 'a']).ids, ['a', 'c']);
    expect(identical(s.retainOnly(['a', 'b', 'c', 'd']), s), isTrue);
  });

  test('equality by ids in order', () {
    expect(const ShareSelection(['a', 'b']), const ShareSelection(['a', 'b']));
    expect(
      const ShareSelection(['a', 'b']),
      isNot(const ShareSelection(['b', 'a'])),
    );
    expect(const ShareSelection().isEmpty, isTrue);
  });
}
