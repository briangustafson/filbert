import 'package:drift/native.dart';
import 'package:filbert/core/clock/clock.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/device/device_info.dart';
import 'package:filbert/core/ids/id_generator.dart';
import 'package:filbert/features/ai/data/prompt_repository.dart';
import 'package:filbert/features/ai/domain/prompt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late DriftPromptRepository repo;

  final start = DateTime.utc(2026, 12, 2, 12);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    clock = FakeClock(start);
    repo = DriftPromptRepository(
      db: db,
      clock: clock,
      ids: UuidV7IdGenerator(clock),
      device: const StoredDeviceInfo(deviceId: 'device-a'),
    );
  });
  tearDown(() => db.close());

  Future<List<Prompt>> all() => repo.watchAll().first;
  Future<List<String>> titles() async => [for (final p in await all()) p.title];
  Future<PromptRecord> row(String id) =>
      (db.select(db.prompts)..where((p) => p.id.equals(id))).getSingle();
  void tick() => clock.advance(const Duration(minutes: 1));

  group('create', () {
    test('stores a trimmed prompt, stamped; not built in', () async {
      final p = await repo.create(
        title: '  Edges ',
        text: '\nCheck my edges.\n',
      );
      expect(p.title, 'Edges');
      expect(p.text, 'Check my edges.');
      expect(p.builtIn, isFalse);
      expect(await all(), [p]);
      final r = await row(p.id);
      expect(r.createdAt, start.millisecondsSinceEpoch);
      expect(r.updatedAt, start.millisecondsSinceEpoch);
      expect(r.updatedByDeviceId, 'device-a');
      expect(r.deletedAt, isNull);
    });

    test('refuses a blank title or text', () async {
      expect(() => repo.create(title: '  ', text: 'Text'), throwsArgumentError);
      expect(
        () => repo.create(title: 'Title', text: '\n '),
        throwsArgumentError,
      );
      expect(await all(), isEmpty);
    });
  });

  test('listed by title, ignoring case', () async {
    for (final title in ['brushwork', 'Edges', 'atmosphere', 'Color']) {
      await repo.create(title: title, text: 'x');
    }
    expect(await titles(), ['atmosphere', 'brushwork', 'Color', 'Edges']);
  });

  group('update', () {
    test('changes title and text, trimmed, and stamps it', () async {
      final p = await repo.create(title: 'Edges', text: 'Old');
      tick();
      await repo.update(p.id, title: ' Soft edges ', text: ' New ');
      expect((await all()).single.title, 'Soft edges');
      expect((await all()).single.text, 'New');
      final r = await row(p.id);
      expect(
        r.updatedAt,
        start.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
      );
      expect(r.createdAt, start.millisecondsSinceEpoch);
    });

    test('no change: not stamped', () async {
      final p = await repo.create(title: 'Edges', text: 'Text');
      tick();
      await repo.update(p.id, title: 'Edges ', text: 'Text');
      expect((await row(p.id)).updatedAt, start.millisecondsSinceEpoch);
    });

    test('refuses a blank title or text', () async {
      final p = await repo.create(title: 'Edges', text: 'Text');
      expect(
        () => repo.update(p.id, title: '', text: 'Text'),
        throwsArgumentError,
      );
      expect(
        () => repo.update(p.id, title: 'Edges', text: ' '),
        throwsArgumentError,
      );
    });

    test('an unknown or deleted prompt', () async {
      expect(
        () => repo.update('nope', title: 'a', text: 'b'),
        throwsA(isA<PromptNotFoundException>()),
      );
      final p = await repo.create(title: 'Edges', text: 'Text');
      await repo.delete(p.id);
      expect(
        () => repo.update(p.id, title: 'a', text: 'b'),
        throwsA(isA<PromptNotFoundException>()),
      );
    });
  });

  group('delete', () {
    test('tombstones it: gone from the list, row kept', () async {
      final p = await repo.create(title: 'Edges', text: 'Text');
      final keep = await repo.create(title: 'Values', text: 'Text');
      tick();
      await repo.delete(p.id);
      expect(await all(), [keep]);
      final r = await row(p.id);
      final now = start.add(const Duration(minutes: 1)).millisecondsSinceEpoch;
      expect(r.deletedAt, now);
      expect(r.updatedAt, now);
    });

    test('twice, or an unknown id: nothing happens', () async {
      final p = await repo.create(title: 'Edges', text: 'Text');
      await repo.delete(p.id);
      tick();
      await repo.delete(p.id);
      await repo.delete('nope');
      expect((await row(p.id)).deletedAt, start.millisecondsSinceEpoch);
    });
  });

  test('the list follows changes', () async {
    final seen = <List<String>>[];
    final sub = repo.watchAll().listen(
      (ps) => seen.add([for (final p in ps) p.title]),
    );
    addTearDown(sub.cancel);
    await pumpEventQueue();
    final p = await repo.create(title: 'Edges', text: 'Text');
    await pumpEventQueue();
    await repo.delete(p.id);
    await pumpEventQueue();
    expect(seen, [
      <String>[],
      ['Edges'],
      <String>[],
    ]);
  });
}
