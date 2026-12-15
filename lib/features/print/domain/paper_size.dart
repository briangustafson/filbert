/// Paper a print can go on (m5-design §2 proposal 1), in portrait.
enum PaperSize {
  letter('letter', 'Letter', 8.5, 11),
  legal('legal', 'Legal', 8.5, 14),
  tabloid('tabloid', 'Tabloid', 11, 17),
  a4('a4', 'A4', 210 / 25.4, 297 / 25.4),
  a3('a3', 'A3', 297 / 25.4, 420 / 25.4);

  const PaperSize(this.code, this.label, this.width, this.height);

  /// Stored value.
  final String code;

  /// Shown in the paper menu.
  final String label;

  /// Portrait width and height, in inches.
  final double width;
  final double height;

  /// The paper menu's entry: the name and its size in inches, e.g.
  /// "Letter (8.5 × 11 in)".
  String get menuLabel => '$label (${_in(width)} × ${_in(height)} in)';

  static String _in(double v) =>
      v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  /// Null for an unknown code.
  static PaperSize? fromCode(Object? code) =>
      values.where((p) => p.code == code).firstOrNull;
}
