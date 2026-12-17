import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../db/app_database.dart';
import '../db/app_meta_keys.dart';

part 'app_settings.g.dart';

/// The Units setting (m1-design §3.9).
enum UnitsSetting {
  /// From the device's region.
  automatic('auto'),
  inches('in'),
  centimeters('cm');

  const UnitsSetting(this.code);

  /// Stored value.
  final String code;

  /// Unknown or missing values read as [automatic].
  static UnitsSetting fromCode(String? code) =>
      values.firstWhere((u) => u.code == code, orElse: () => automatic);
}

/// Which projects the Projects page shows (m7-design §3.5).
enum ProjectFilter {
  all('All', null),
  todo('To do', ProjectStatus.todo),
  inProgress('In progress', ProjectStatus.inProgress),
  completed('Completed', ProjectStatus.completed);

  const ProjectFilter(this.label, this.status);

  final String label;

  /// The status shown; null shows every project.
  final ProjectStatus? status;

  /// Unknown or missing values read as [all].
  static ProjectFilter fromName(String? name) =>
      values.firstWhere((f) => f.name == name, orElse: () => all);
}

/// App-wide settings (m1-design §3.9). Local to this device.
class AppSettings {
  const AppSettings({
    this.autoCropOnAdd = true,
    this.units = UnitsSetting.automatic,
    this.photosAsList = false,
    this.projectFilter = ProjectFilter.all,
  });

  /// Open the auto-crop review for photos added to a project's grid.
  final bool autoCropOnAdd;

  final UnitsSetting units;

  /// Show a project's photos as a list with their dates instead of a grid
  /// (m1-design §3.3).
  final bool photosAsList;

  /// Which projects the Projects page shows (m7-design §3.5).
  final ProjectFilter projectFilter;

  AppSettings copyWith({
    bool? autoCropOnAdd,
    UnitsSetting? units,
    bool? photosAsList,
    ProjectFilter? projectFilter,
  }) => AppSettings(
    autoCropOnAdd: autoCropOnAdd ?? this.autoCropOnAdd,
    units: units ?? this.units,
    photosAsList: photosAsList ?? this.photosAsList,
    projectFilter: projectFilter ?? this.projectFilter,
  );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.autoCropOnAdd == autoCropOnAdd &&
      other.units == units &&
      other.photosAsList == photosAsList &&
      other.projectFilter == projectFilter;

  @override
  int get hashCode =>
      Object.hash(autoCropOnAdd, units, photosAsList, projectFilter);

  @override
  String toString() =>
      'AppSettings($autoCropOnAdd, $units, $photosAsList, $projectFilter)';
}

/// Reads and writes [AppSettings]. Local-only (`app_meta`).
abstract interface class SettingsStore {
  /// The settings now and after every change.
  Stream<AppSettings> watch();

  Future<void> setAutoCropOnAdd(bool value);

  Future<void> setUnits(UnitsSetting value);

  Future<void> setPhotosAsList(bool value);

  Future<void> setProjectFilter(ProjectFilter value);

  /// The folder the Mac's save dialog last saved an export to (m3-design
  /// §3.5); null before the first.
  Future<String?> exportFolder();

  Future<void> setExportFolder(String path);

  /// The folder the Mac's Open ChatGPT last saved photos to (m4-design
  /// §5.3); null before the first.
  Future<String?> aiHandoffFolder();

  Future<void> setAiHandoffFolder(String path);
}

class DriftSettingsStore implements SettingsStore {
  DriftSettingsStore(this._db);

  final AppDatabase _db;

  @override
  Stream<AppSettings> watch() =>
      (_db.select(_db.appMeta)..where(
            (m) => m.key.isIn([
              AppMetaKeys.autoCropOnAdd,
              AppMetaKeys.units,
              AppMetaKeys.photosView,
              AppMetaKeys.projectFilter,
            ]),
          ))
          .watch()
          .map((rows) {
            final values = {for (final r in rows) r.key: r.value};
            return AppSettings(
              autoCropOnAdd: values[AppMetaKeys.autoCropOnAdd] != 'false',
              units: UnitsSetting.fromCode(values[AppMetaKeys.units]),
              photosAsList: values[AppMetaKeys.photosView] == 'list',
              projectFilter: ProjectFilter.fromName(
                values[AppMetaKeys.projectFilter],
              ),
            );
          });

  @override
  Future<void> setAutoCropOnAdd(bool value) =>
      _put(AppMetaKeys.autoCropOnAdd, value ? 'true' : 'false');

  @override
  Future<void> setUnits(UnitsSetting value) =>
      _put(AppMetaKeys.units, value.code);

  @override
  Future<void> setPhotosAsList(bool value) =>
      _put(AppMetaKeys.photosView, value ? 'list' : 'grid');

  @override
  Future<void> setProjectFilter(ProjectFilter value) =>
      _put(AppMetaKeys.projectFilter, value.name);

  @override
  Future<String?> exportFolder() => _get(AppMetaKeys.exportFolder);

  @override
  Future<void> setExportFolder(String path) =>
      _put(AppMetaKeys.exportFolder, path);

  @override
  Future<String?> aiHandoffFolder() => _get(AppMetaKeys.aiHandoffFolder);

  @override
  Future<void> setAiHandoffFolder(String path) =>
      _put(AppMetaKeys.aiHandoffFolder, path);

  Future<String?> _get(String key) async => (await (_db.select(
    _db.appMeta,
  )..where((m) => m.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _put(String key, String value) => _db
      .into(_db.appMeta)
      .insertOnConflictUpdate(AppMetaCompanion.insert(key: key, value: value));
}

@Riverpod(keepAlive: true)
SettingsStore settingsStore(Ref ref) =>
    DriftSettingsStore(ref.watch(databaseProvider));

/// The current settings; defaults until they've loaded.
@Riverpod(keepAlive: true)
Stream<AppSettings> appSettings(Ref ref) =>
    ref.watch(settingsStoreProvider).watch();
