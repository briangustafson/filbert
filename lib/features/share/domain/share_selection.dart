/// The photos ticked in select mode, in the order they were ticked
/// (m6-design §3.2). Immutable; each change returns a new selection.
class ShareSelection {
  const ShareSelection([this.ids = const []]);

  /// The ticked photo ids, first ticked first.
  final List<String> ids;

  bool get isEmpty => ids.isEmpty;
  int get length => ids.length;

  /// [id]'s number, from 1, or null if it isn't ticked.
  int? numberOf(String id) {
    final i = ids.indexOf(id);
    return i < 0 ? null : i + 1;
  }

  /// Ticks [id] as the last, or unticks it, closing the gap so those after
  /// it move up one.
  ShareSelection toggle(String id) => ShareSelection(
    ids.contains(id) ? [...ids.where((i) => i != id)] : [...ids, id],
  );

  /// Only the ids in [live], in the same order: a deleted photo drops out.
  ShareSelection retainOnly(Iterable<String> live) {
    final keep = live.toSet();
    if (ids.every(keep.contains)) return this;
    return ShareSelection([...ids.where(keep.contains)]);
  }

  @override
  bool operator ==(Object other) =>
      other is ShareSelection &&
      other.ids.length == ids.length &&
      Iterable.generate(ids.length).every((i) => other.ids[i] == ids[i]);

  @override
  int get hashCode => Object.hashAll(ids);

  @override
  String toString() => 'ShareSelection($ids)';
}
