import 'dart:io';

import 'package:stark_lan/stark_lan.dart';
import 'package:test/test.dart';

void main() {
  const validFp =
      '9f4a221100bcdeff1234567890abcdef1234567890abcdef1234567890abcd08';

  group('InMemoryCredentialStore & PairedDevice', () {
    test('saves, retrieves, lists, removes, and clears devices', () async {
      final store = InMemoryCredentialStore();
      final device = PairedDevice(
        deviceId: 'dev-1',
        name: 'Workstation',
        certificateFingerprint: validFp,
        clientId: 'client-1',
        accessToken: 'tok-1',
        refreshToken: 'ref-1',
        port: 8443,
        pairedAt: DateTime.utc(2026, 1, 1),
        lastKnownHost: '192.168.1.20',
      );

      await store.saveDevice(device);
      expect(await store.getDevice('dev-1'), isNotNull);
      expect((await store.listDevices()).length, 1);

      await store.removeDevice('dev-1');
      expect(await store.getDevice('dev-1'), isNull);

      await store.saveDevice(device);
      await store.clear();
      expect(await store.listDevices(), isEmpty);
    });

    test('serializes and deserializes PairedDevice JSON cleanly', () {
      final device = PairedDevice(
        deviceId: 'dev-2',
        name: 'Pi-Node',
        certificateFingerprint: validFp,
        clientId: 'client-2',
        accessToken: 'tok-2',
        refreshToken: 'ref-2',
        port: 8443,
        pairedAt: DateTime.utc(2026, 5, 10, 12, 30),
      );

      final restored = PairedDevice.fromJson(device.toJson());
      expect(restored.deviceId, device.deviceId);
      expect(restored.name, device.name);
      expect(restored.certificateFingerprint, device.certificateFingerprint);
      expect(restored.clientId, device.clientId);
      expect(restored.accessToken, device.accessToken);
      expect(restored.refreshToken, device.refreshToken);
      expect(restored.port, device.port);
      expect(restored.pairedAt, device.pairedAt);
    });
  });

  group('FileCredentialStore', () {
    test('persists paired devices across store instances', () async {
      final tempDir = await Directory.systemTemp.createTemp('stark_lan_store_');
      addTearDown(() => tempDir.delete(recursive: true));
      final file = File('${tempDir.path}/devices.json');

      final device = PairedDevice(
        deviceId: 'dev-file-1',
        name: 'Desktop',
        certificateFingerprint: validFp,
        clientId: 'c1',
        accessToken: 'acc-1',
        refreshToken: 'ref-1',
        port: 8443,
        pairedAt: DateTime.utc(2026, 6, 1),
      );

      final store1 = FileCredentialStore(file);
      await store1.saveDevice(device);

      // Read from a fresh FileCredentialStore instance pointing to same file.
      final store2 = FileCredentialStore(file);
      final loaded = await store2.getDevice('dev-file-1');
      expect(loaded, isNotNull);
      expect(loaded!.accessToken, 'acc-1');
      expect((await store2.listDevices()).length, 1);

      await store2.removeDevice('dev-file-1');
      expect(await store2.getDevice('dev-file-1'), isNull);
    });
  });
}
