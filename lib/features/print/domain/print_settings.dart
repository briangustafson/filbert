import '../../../core/units/length_unit.dart';
import 'paper_size.dart';

/// Which way the paper runs (m5-design §2 proposal 2).
enum PrintOrientation {
  /// Whichever needs fewer pages; portrait on a tie.
  auto,
  portrait,
  landscape;

  static PrintOrientation? fromName(Object? name) =>
      values.where((o) => o.name == name).firstOrNull;
}

/// The paper settings remembered on this device (m5-design §3.5): paper,
/// orientation, margin and overlap in [unit], and the optional overview
/// page.
class PrintSettings {
  const PrintSettings({
    required this.paper,
    this.orientation = PrintOrientation.auto,
    required this.margin,
    required this.overlap,
    required this.unit,
    this.overview = true,
  });

  /// Letter and 0.5 in for inches; A4 and 1.2 cm (12 mm) for centimetres.
  factory PrintSettings.defaults(LengthUnit unit) => switch (unit) {
    LengthUnit.inches => const PrintSettings(
      paper: PaperSize.letter,
      margin: 0.5,
      overlap: 0.5,
      unit: LengthUnit.inches,
    ),
    LengthUnit.centimeters => const PrintSettings(
      paper: PaperSize.a4,
      margin: 1.2,
      overlap: 1.2,
      unit: LengthUnit.centimeters,
    ),
  };

  final PaperSize paper;
  final PrintOrientation orientation;

  /// The same on all four sides, in [unit].
  final double margin;

  /// How much neighbouring pages share, in [unit]; only used when a print
  /// takes more than one page.
  final double overlap;

  /// The unit [margin] and [overlap] are in and shown in.
  final LengthUnit unit;

  /// Print an overview page first when the print takes several pages.
  final bool overview;

  /// Margin limits: 0.25–2 in, 0.6–5 cm.
  static double minMargin(LengthUnit unit) => _inUnit(0.25, 0.6, unit);
  static double maxMargin(LengthUnit unit) => _inUnit(2, 5, unit);

  /// Overlap limits: 0–2 in, 0–5 cm.
  static double maxOverlap(LengthUnit unit) => _inUnit(2, 5, unit);

  /// Stepper steps: an eighth of an inch, 2 mm.
  static double step(LengthUnit unit) => _inUnit(0.125, 0.2, unit);

  static double _inUnit(double inches, double cm, LengthUnit unit) =>
      unit == LengthUnit.inches ? inches : cm;

  /// [margin] in inches.
  double get marginInches => toInches(margin, unit);

  /// [overlap] in inches.
  double get overlapInches => toInches(overlap, unit);

  static double toInches(double value, LengthUnit unit) =>
      unit == LengthUnit.inches ? value : value / 2.54;

  static double fromInches(double inches, LengthUnit unit) =>
      unit == LengthUnit.inches ? inches : inches * 2.54;

  /// Margin and overlap kept within their limits.
  PrintSettings copyWith({
    PaperSize? paper,
    PrintOrientation? orientation,
    double? margin,
    double? overlap,
    bool? overview,
  }) => PrintSettings(
    paper: paper ?? this.paper,
    orientation: orientation ?? this.orientation,
    margin: (margin ?? this.margin).clamp(minMargin(unit), maxMargin(unit)),
    overlap: (overlap ?? this.overlap).clamp(0, maxOverlap(unit)),
    unit: unit,
    overview: overview ?? this.overview,
  );

  Map<String, Object?> toJson() => {
    'paper': paper.code,
    'orientation': orientation.name,
    'margin': margin,
    'overlap': overlap,
    'unit': unit.code,
    'overview': overview,
  };

  /// Missing, unknown or out-of-range values take the defaults for the
  /// stored unit, or [defaultUnit] when that is missing too.
  factory PrintSettings.fromJson(Object? json, LengthUnit defaultUnit) {
    if (json is! Map) return PrintSettings.defaults(defaultUnit);
    final unit =
        LengthUnit.values.where((u) => u.code == json['unit']).firstOrNull ??
        defaultUnit;
    final d = PrintSettings.defaults(unit);
    double number(Object? v, double fallback, double min, double max) =>
        v is num && v.isFinite && v >= min && v <= max
        ? v.toDouble()
        : fallback;
    final overview = json['overview'];
    return PrintSettings(
      paper: PaperSize.fromCode(json['paper']) ?? d.paper,
      orientation:
          PrintOrientation.fromName(json['orientation']) ?? d.orientation,
      margin: number(
        json['margin'],
        d.margin,
        minMargin(unit),
        maxMargin(unit),
      ),
      overlap: number(json['overlap'], d.overlap, 0, maxOverlap(unit)),
      unit: unit,
      overview: overview is bool ? overview : d.overview,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PrintSettings &&
      other.paper == paper &&
      other.orientation == orientation &&
      other.margin == margin &&
      other.overlap == overlap &&
      other.unit == unit &&
      other.overview == overview;

  @override
  int get hashCode =>
      Object.hash(paper, orientation, margin, overlap, unit, overview);

  @override
  String toString() => 'PrintSettings(${toJson()})';
}
