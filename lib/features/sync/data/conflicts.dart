import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sync_engine/sync_engine.dart';

import '../../../core/db/app_database.dart';
import '../../photos/data/image_repository.dart';
import '../../photos/domain/project_image.dart';
import '../../projects/domain/project.dart';
import '../../projects/domain/size_presets.dart';
import 'sync_providers.dart';
import 'sync_settings.dart';

part 'conflicts.g.dart';

/// One side of a conflict (m3-design §7.2).
@immutable
class ConflictVersion {
  const ConflictVersion({
    required this.deviceName,
    required this.changedAt,
    required this.deleted,
  });

  /// Who made it; null when unknown ("another device": pushed before
  /// device names were written, T10).
  final String? deviceName;

  /// When it was edited, or deleted.
  final DateTime changedAt;
  final bool deleted;
}

/// A project field that differs: its label and both values, as shown.
typedef FieldDiff = ({String label, String here, String there});

sealed class ConflictDetail {
  const ConflictDetail();

  /// Whether the user could tell the two versions apart.
  bool get visible;
}

/// The project fields that differ (name, size, notes, reference photo).
class ProjectConflictDetail extends ConflictDetail {
  const ProjectConflictDetail({
    required this.fields,
    required this.referenceChanged,
    this.hereReference,
    this.thereReference,
    this.finalChanged = false,
    this.hereFinal,
    this.thereFinal,
  });

  final List<FieldDiff> fields;
  final bool referenceChanged;
  final ProjectImage? hereReference;
  final ProjectImage? thereReference;

  /// The final painting differs (m7-design §4.3).
  final bool finalChanged;
  final ProjectImage? hereFinal;
  final ProjectImage? thereFinal;

  @override
  bool get visible => fields.isNotEmpty || referenceChanged || finalChanged;
}

/// The same photo with each version's crop and rotation.
class ImageConflictDetail extends ConflictDetail {
  const ImageConflictDetail({required this.here, required this.there});

  final ProjectImage here;
  final ProjectImage there;

  @override
  bool get visible => here.edits != there.edits;
}

/// A record changed here and on another device, waiting for the user.
@immutable
class SyncConflictView {
  const SyncConflictView({
    required this.key,
    required this.title,
    required this.here,
    required this.there,
    required this.detail,
  });

  final RecordKey key;

  /// The project's name (for a photo, its project's).
  final String title;

  /// This device's version.
  final ConflictVersion here;

  /// The other device's version.
  final ConflictVersion there;
  final ConflictDetail detail;

  bool get visible => here.deleted != there.deleted || detail.visible;

  /// The newer version, preselected (§7.2); ties keep this device's.
  bool get thereIsNewer => there.changedAt.isAfter(here.changedAt);
}

abstract interface class ConflictRepository {
  /// The conflicts the user can see, oldest first, live.
  Stream<List<SyncConflictView>> watch();

  /// Keeps this device's version (pushed over the other on the next pass)
  /// or the other one (applied here), m3-design §7.2.
  Future<void> resolve(RecordKey key, {required bool keepHere});

  /// Settles conflicts whose versions look the same, keeping the newer
  /// (decided in T10). Returns how many.
  Future<int> resolveInvisible();
}

/// Reads `sync_conflicts` and both versions of each record.
class DriftConflictRepository implements ConflictRepository {
  DriftConflictRepository({
    required this._db,
    required this._local,
    required this._engine,
    required this._deviceName,
  });

  final AppDatabase _db;
  final LocalStore _local;
  final SyncEngine Function() _engine;
  final String? Function() _deviceName;
  static const _codec = RecordCodec();

  @override
  Stream<List<SyncConflictView>> watch() =>
      (_db.select(_db.syncConflicts)
            ..orderBy([(c) => OrderingTerm(expression: c.detectedAt)]))
          .watch()
          .asyncMap((rows) async {
            final views = <SyncConflictView>[];
            for (final row in rows) {
              final view = await _view(row);
              if (view != null && view.visible) views.add(view);
            }
            return views;
          });

  @override
  Future<void> resolve(RecordKey key, {required bool keepHere}) =>
      _engine().resolveConflict(key, keepLocal: keepHere);

  @override
  Future<int> resolveInvisible() async {
    var resolved = 0;
    for (final row in await _db.select(_db.syncConflicts).get()) {
      final view = await _view(row);
      if (view == null || view.visible) continue;
      await _engine().resolveConflict(view.key, keepLocal: !view.thereIsNewer);
      resolved++;
    }
    return resolved;
  }

  Future<SyncConflictView?> _view(SyncConflictRow row) async {
    final kind = RecordKind.fromWire(row.kind);
    // View prefs and prompts settle by themselves (newest wins).
    if (kind == null || kind.newestWins) return null;
    final key = (kind: kind, id: row.recordId);
    final here = await _local.record(key);
    final decoded = _codec.decode(row.remoteJson);
    // A version from a newer Filbert can't be shown; it waits for an update.
    if (here == null || decoded is! DecodedRecord) return null;
    final there = decoded.record;

    final ConflictDetail detail;
    final String title;
    switch (kind) {
      case RecordKind.project:
        title = here.fields['name'] as String? ?? '';
        detail = await _projectDetail(here, there);
      case RecordKind.image:
        final project = await _local.record((
          kind: RecordKind.project,
          id: here.projectId ?? '',
        ));
        title = project?.fields['name'] as String? ?? '';
        final image = await _image(here.id);
        if (image == null) return null;
        detail = ImageConflictDetail(
          here: image,
          there: image.withEdits(Edits.fromJson(there.fields['edits'])),
        );
      case RecordKind.viewPrefs || RecordKind.prompt:
        return null;
    }
    return SyncConflictView(
      key: key,
      title: title,
      here: _version(here, _deviceName()),
      there: _version(there, RecordCodec.deviceNameOf(row.remoteJson)),
      detail: detail,
    );
  }

  static ConflictVersion _version(SyncRecord r, String? deviceName) =>
      ConflictVersion(
        deviceName: deviceName,
        changedAt: DateTime.fromMillisecondsSinceEpoch(
          r.deletedAt ?? r.updatedAt,
          isUtc: true,
        ),
        deleted: r.isDeleted,
      );

  Future<ProjectConflictDetail> _projectDetail(
    SyncRecord here,
    SyncRecord there,
  ) async {
    final fields = <FieldDiff>[];
    void compare(String label, String a, String b) {
      if (a != b) fields.add((label: label, here: a, there: b));
    }

    compare('Name', '${here.fields['name']}', '${there.fields['name']}');
    compare(
      'Size',
      sizeLabel(projectSizeFromJson(here.fields['size'])),
      sizeLabel(projectSizeFromJson(there.fields['size'])),
    );
    compare(
      'Notes',
      here.fields['startNotes'] as String? ?? '',
      there.fields['startNotes'] as String? ?? '',
    );
    String status(SyncRecord r) =>
        ProjectStatus.fromWire(r.fields['status'] as String?).label;
    compare('Status', status(here), status(there));
    final hereRef = here.fields['referenceImageId'] as String?;
    final thereRef = there.fields['referenceImageId'] as String?;
    final hereFinal = here.fields['finalImageId'] as String?;
    final thereFinal = there.fields['finalImageId'] as String?;
    return ProjectConflictDetail(
      fields: fields,
      referenceChanged: hereRef != thereRef,
      hereReference: hereRef == null ? null : await _image(hereRef),
      thereReference: thereRef == null ? null : await _image(thereRef),
      finalChanged: hereFinal != thereFinal,
      hereFinal: hereFinal == null ? null : await _image(hereFinal),
      thereFinal: thereFinal == null ? null : await _image(thereFinal),
    );
  }

  Future<ProjectImage?> _image(String id) async {
    final row = await (_db.select(
      _db.images,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : DriftImageRepository.toProjectImage(row);
  }
}

/// A project's size from its record JSON (m3-design §5).
ProjectSize projectSizeFromJson(Object? json) {
  final size = json is Map ? json : const {};
  double real(Object? v) => (v as num?)?.toDouble() ?? 0;
  return switch (size['kind']) {
    'ratio' => RatioSize(real(size['w']), real(size['h'])),
    'physical' => PhysicalSize(
      real(size['width']),
      real(size['height']),
      LengthUnit.fromCode(size['unit'] as String? ?? 'in'),
    ),
    _ => const NoSize(),
  };
}

@Riverpod(keepAlive: true)
ConflictRepository conflictRepository(Ref ref) => DriftConflictRepository(
  db: ref.watch(databaseProvider),
  local: ref.watch(localStoreProvider),
  engine: () => ref.read(syncEngineProvider),
  deviceName: () => ref.read(syncSettingsProvider).value?.deviceName,
);

/// The conflicts waiting for the user (the project list's badge, the
/// Conflicts screen).
@Riverpod(keepAlive: true)
Stream<List<SyncConflictView>> syncConflicts(Ref ref) =>
    ref.watch(conflictRepositoryProvider).watch();
