import 'package:drift/drift.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/clock/clock.dart';
import '../../../core/db/app_database.dart';
import '../../../core/device/device_info.dart';
import '../../../core/ids/id_generator.dart';
import '../domain/prompt.dart';

part 'prompt_repository.g.dart';

/// The user's own Ask AI prompts (m4-design §4.3), shared by all projects.
/// Built-ins aren't stored here.
abstract interface class PromptRepository {
  /// Live prompts, by title (ignoring case).
  Stream<List<Prompt>> watchAll();

  /// Adds a prompt. Title and text are trimmed; throws [ArgumentError] if
  /// either is blank.
  Future<Prompt> create({required String title, required String text});

  /// Changes a prompt's title and text, trimmed. Does nothing if neither
  /// changes. Throws [ArgumentError] for a blank one, and
  /// [PromptNotFoundException] for an unknown or deleted id.
  Future<void> update(String id, {required String title, required String text});

  /// Tombstones the prompt. No-op if already deleted.
  Future<void> delete(String id);
}

class PromptNotFoundException implements Exception {
  const PromptNotFoundException(this.id);

  final String id;

  @override
  String toString() => 'PromptNotFoundException: no prompt with id $id';
}

class DriftPromptRepository implements PromptRepository {
  DriftPromptRepository({
    required this._db,
    required this._clock,
    required this._ids,
    required this._device,
  });

  final AppDatabase _db;
  final Clock _clock;
  final IdGenerator _ids;
  final DeviceInfo _device;

  $PromptsTable get _prompts => _db.prompts;

  @override
  Stream<List<Prompt>> watchAll() {
    final query = _db.select(_prompts)
      ..where((p) => p.deletedAt.isNull())
      ..orderBy([
        (p) => OrderingTerm.asc(p.title.collate(Collate.noCase)),
        (p) => OrderingTerm.asc(p.id),
      ]);
    return query.watch().map((rows) => rows.map(_toPrompt).toList());
  }

  @override
  Future<Prompt> create({required String title, required String text}) async {
    final (t, b) = _checked(title, text);
    final now = _clock.now().millisecondsSinceEpoch;
    final row = PromptRecord(
      id: _ids.newId(),
      createdAt: now,
      updatedAt: now,
      updatedByDeviceId: _device.deviceId,
      title: t,
      body: b,
    );
    await _db.into(_prompts).insert(row);
    return _toPrompt(row);
  }

  @override
  Future<void> update(
    String id, {
    required String title,
    required String text,
  }) async {
    final (t, b) = _checked(title, text);
    await _db.transaction(() async {
      final row = await _live(id);
      if (row == null) throw PromptNotFoundException(id);
      if (row.title == t && row.body == b) return;
      await (_db.update(_prompts)..where((p) => p.id.equals(id))).write(
        PromptsCompanion(
          title: Value(t),
          body: Value(b),
          updatedAt: Value(_clock.now().millisecondsSinceEpoch),
          updatedByDeviceId: Value(_device.deviceId),
        ),
      );
    });
  }

  @override
  Future<void> delete(String id) => _db.transaction(() async {
    if (await _live(id) == null) return;
    final now = _clock.now().millisecondsSinceEpoch;
    await (_db.update(_prompts)..where((p) => p.id.equals(id))).write(
      PromptsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        updatedByDeviceId: Value(_device.deviceId),
      ),
    );
  });

  Future<PromptRecord?> _live(String id) => (_db.select(
    _prompts,
  )..where((p) => p.id.equals(id) & p.deletedAt.isNull())).getSingleOrNull();

  static (String, String) _checked(String title, String text) {
    final t = title.trim(), b = text.trim();
    if (t.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Must not be blank');
    }
    if (b.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Must not be blank');
    }
    return (t, b);
  }

  static Prompt _toPrompt(PromptRecord r) =>
      Prompt(id: r.id, title: r.title, text: r.body);
}

@Riverpod(keepAlive: true)
PromptRepository promptRepository(Ref ref) => DriftPromptRepository(
  db: ref.watch(databaseProvider),
  clock: ref.watch(clockProvider),
  ids: ref.watch(idGeneratorProvider),
  device: ref.watch(deviceInfoProvider),
);
