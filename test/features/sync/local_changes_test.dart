import 'package:drift/native.dart';
import 'package:filbert/core/clock/clock.dart';
import 'package:filbert/core/db/app_database.dart';
import 'package:filbert/core/device/device_info.dart';
import 'package:filbert/core/ids/id_generator.dart';
import 'package:filbert/features/ai/data/prompt_repository.dart';
import 'package:filbert/features/sync/data/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saving or deleting an own prompt triggers sync', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    final clock = FakeClock(DateTime.utc(2026, 12, 2));
    final prompts = DriftPromptRepository(
      db: db,
      clock: clock,
      ids: UuidV7IdGenerator(clock),
      device: const StoredDeviceInfo(deviceId: 'device-a'),
    );

    var fired = 0;
    final sub = container.read(localChangesProvider).listen((_) => fired++);
    addTearDown(sub.cancel);

    final saved = await prompts.create(title: 'Edges', text: 'Too hard?');
    await pumpEventQueue();
    expect(fired, greaterThan(0));

    fired = 0;
    await prompts.delete(saved.id);
    await pumpEventQueue();
    expect(fired, greaterThan(0));
  });
}
