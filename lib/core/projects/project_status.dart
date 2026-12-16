/// Where a project stands (m7-design §3.1). Changed only by the painter.
///
/// The names are stored in the database and in sync records; don't rename
/// them.
enum ProjectStatus {
  todo('To do'),
  inProgress('In progress'),
  completed('Completed');

  const ProjectStatus(this.label);

  /// How the status reads in the UI.
  final String label;

  /// The status stored as [wire]; one this app doesn't know reads as
  /// [inProgress] (m7-design §4.2).
  static ProjectStatus fromWire(String? wire) =>
      values.firstWhere((s) => s.name == wire, orElse: () => inProgress);
}
