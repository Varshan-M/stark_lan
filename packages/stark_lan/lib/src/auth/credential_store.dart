import 'paired_device.dart';

/// Abstract storage interface for paired device credentials.
///
/// Production apps should use a secure OS-backed implementation (e.g. Keychain /
/// Keystore), while tests can use [InMemoryCredentialStore].
abstract interface class CredentialStore {
  /// Persists or updates a [PairedDevice].
  Future<void> saveDevice(PairedDevice device);

  /// Retrieves a [PairedDevice] by [deviceId], or `null` if not paired.
  Future<PairedDevice?> getDevice(String deviceId);

  /// Returns all paired devices.
  Future<List<PairedDevice>> listDevices();

  /// Removes a paired device by [deviceId].
  Future<void> removeDevice(String deviceId);

  /// Removes all paired devices.
  Future<void> clear();
}

/// In-memory [CredentialStore] implementation for unit and security tests.
class InMemoryCredentialStore implements CredentialStore {
  final Map<String, PairedDevice> _devices = <String, PairedDevice>{};

  @override
  Future<void> saveDevice(PairedDevice device) async {
    _devices[device.deviceId] = device;
  }

  @override
  Future<PairedDevice?> getDevice(String deviceId) async => _devices[deviceId];

  @override
  Future<List<PairedDevice>> listDevices() async =>
      List<PairedDevice>.unmodifiable(_devices.values);

  @override
  Future<void> removeDevice(String deviceId) async {
    _devices.remove(deviceId);
  }

  @override
  Future<void> clear() async {
    _devices.clear();
  }
}
