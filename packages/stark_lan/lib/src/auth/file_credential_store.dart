import 'dart:convert';
import 'dart:io';

import 'credential_store.dart';
import 'paired_device.dart';

/// Pure-Dart file-backed [CredentialStore] that persists [PairedDevice]
/// credentials across app or CLI restarts.
///
/// Uses atomic temporary-file writes when saving so partial writes do not
/// corrupt stored pairings.
class FileCredentialStore implements CredentialStore {
  /// Creates a [FileCredentialStore] backed by [file].
  FileCredentialStore(this.file);

  /// JSON file where paired devices are persisted.
  final File file;

  Future<Map<String, PairedDevice>> _loadMap() async {
    if (!await file.exists()) {
      return <String, PairedDevice>{};
    }
    final content = await file.readAsString();
    if (content.trim().isEmpty) {
      return <String, PairedDevice>{};
    }
    final decoded = jsonDecode(content) as Map<String, dynamic>;
    final result = <String, PairedDevice>{};
    for (final entry in decoded.entries) {
      result[entry.key] =
          PairedDevice.fromJson(entry.value as Map<String, dynamic>);
    }
    return result;
  }

  Future<void> _saveMap(Map<String, PairedDevice> devices) async {
    await file.parent.create(recursive: true);
    final encoded = jsonEncode(<String, dynamic>{
      for (final entry in devices.entries) entry.key: entry.value.toJson(),
    });
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(encoded, flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<void> saveDevice(PairedDevice device) async {
    final map = await _loadMap();
    map[device.deviceId] = device;
    await _saveMap(map);
  }

  @override
  Future<PairedDevice?> getDevice(String deviceId) async {
    final map = await _loadMap();
    return map[deviceId];
  }

  @override
  Future<List<PairedDevice>> listDevices() async {
    final map = await _loadMap();
    return List<PairedDevice>.unmodifiable(map.values);
  }

  @override
  Future<void> removeDevice(String deviceId) async {
    final map = await _loadMap();
    map.remove(deviceId);
    await _saveMap(map);
  }

  @override
  Future<void> clear() async {
    if (await file.exists()) {
      await file.delete();
    }
  }
}
