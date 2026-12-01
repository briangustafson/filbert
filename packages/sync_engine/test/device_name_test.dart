// The pushing device's name in record files (m3-design §5, T10).
import 'package:sync_engine/src/testing/fake_remote_store.dart';
import 'package:sync_engine/src/testing/memory_local_store.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:test/test.dart';

import 'record_codec_test.dart' show codec, samples;

void main() {
  final project = samples[RecordKind.project]!;

  test('encodeForPush adds the name; decode and the hash ignore it', () {
    final json = codec.encodeForPush(project, deviceName: 'Pixel 11');
    expect(RecordCodec.deviceNameOf(json), 'Pixel 11');
    final decoded = codec.decode(json) as DecodedRecord;
    expect(codec.hash(decoded.record), codec.hash(project));
    expect(codec.encodeForPush(project), codec.encode(project));
    expect(RecordCodec.deviceNameOf(codec.encode(project)), isNull);
  });

  test('pushed records carry the device\'s current name', () async {
    final local = MemoryLocalStore();
    final remote = FakeRemoteStore();
    var name = 'Studio Mac';
    final engine = SyncEngine(
      local: local,
      remote: remote,
      deviceId: 'd1',
      now: () => 0,
      deviceName: () => name,
    );
    await local.write(project);
    await engine.syncOnce();
    final file = remote.named(recordFileName(project.key)).single;
    expect(RecordCodec.deviceNameOf(remote.textOf(file.id)!), 'Studio Mac');

    name = 'Easel Mac';
    await local.write(
      SyncRecord(
        kind: project.kind,
        id: project.id,
        createdAt: project.createdAt,
        updatedAt: project.updatedAt + 1,
        updatedByDeviceId: 'd1',
        fields: {...project.fields, 'name': 'Harbour, later'},
      ),
    );
    await engine.syncOnce();
    expect(RecordCodec.deviceNameOf(remote.textOf(file.id)!), 'Easel Mac');
  });
}
