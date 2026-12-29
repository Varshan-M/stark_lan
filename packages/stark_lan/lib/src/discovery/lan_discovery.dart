import 'dart:async';

import 'package:meta/meta.dart';
import 'package:multicast_dns/multicast_dns.dart';

/// Represents a StarkLAN host discovered on the local network.
@immutable
class DiscoveredHost {
  /// Creates a [DiscoveredHost].
  const DiscoveredHost({
    required this.deviceId,
    required this.host,
    required this.port,
    required this.discoveredAt,
    this.name,
  });

  /// Stable unique identifier advertised by the host.
  final String deviceId;

  /// Resolved LAN IP address or hostname.
  final String host;

  /// Local TLS port advertised by the host.
  final int port;

  /// Timestamp when this host was resolved.
  final DateTime discoveredAt;

  /// Optional human-readable service name.
  final String? name;
}

/// Hook for acquiring and releasing an OS-level multicast lock (such as
/// Android's `WifiManager.MulticastLock`) around mDNS discovery.
abstract interface class MulticastLockHandler {
  /// Acquires the multicast lock before mDNS discovery starts.
  Future<void> acquire();

  /// Releases the multicast lock after mDNS discovery finishes.
  Future<void> release();
}

/// Default no-op [MulticastLockHandler] for platforms that do not require an
/// explicit multicast lock.
class NoopMulticastLockHandler implements MulticastLockHandler {
  /// Creates a [NoopMulticastLockHandler].
  const NoopMulticastLockHandler();

  @override
  Future<void> acquire() async {}

  @override
  Future<void> release() async {}
}

/// Abstract local-network discovery interface for StarkLAN hosts.
abstract interface class LanDiscovery {
  /// Default mDNS service type advertised by StarkLAN hosts.
  static const String defaultServiceType = '_starklan._tcp.local';

  /// Resolves the current LAN address for [deviceId], or `null` if not found
  /// within [timeout].
  Future<DiscoveredHost?> discoverDevice(
    String deviceId, {
    Duration timeout = const Duration(seconds: 4),
  });

  /// Invalidates any cached address for [deviceId] (or all devices if `null`).
  void invalidateCache([String? deviceId]);

  /// Releases any underlying sockets or timers.
  Future<void> dispose();
}

/// mDNS-based [LanDiscovery] implementation using `package:multicast_dns`.
///
/// On Android, ensure `CHANGE_WIFI_MULTICAST_STATE` and a `MulticastLock` are
/// acquired while discovering. On iOS 14+, ensure
/// `NSLocalNetworkUsageDescription` and `NSBonjourServices` (`_starklan._tcp`)
/// are configured in `Info.plist`.
class MdnsLanDiscovery implements LanDiscovery {
  /// Creates an [MdnsLanDiscovery].
  MdnsLanDiscovery({
    this.serviceType = LanDiscovery.defaultServiceType,
    MDnsClient? client,
    this.multicastLock,
  }) : _client = client ?? MDnsClient();

  /// mDNS service type to query.
  final String serviceType;

  /// Optional OS multicast lock handler acquired during discovery.
  final MulticastLockHandler? multicastLock;

  final MDnsClient _client;
  final Map<String, DiscoveredHost> _cache = <String, DiscoveredHost>{};
  bool _started = false;

  Future<void> _ensureStarted() async {
    if (_started) return;
    await _client.start();
    _started = true;
  }

  @override
  Future<DiscoveredHost?> discoverDevice(
    String deviceId, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final cached = _cache[deviceId];
    if (cached != null) return cached;

    await multicastLock?.acquire();
    try {
      await _ensureStarted();

      final completer = Completer<DiscoveredHost?>();
      final timer = Timer(timeout, () {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      });

      unawaited(_lookupLoop(deviceId, completer));

      final result = await completer.future;
      timer.cancel();
      if (result != null) {
        _cache[deviceId] = result;
      }
      return result;
    } finally {
      await multicastLock?.release();
    }
  }

  Future<void> _lookupLoop(
    String deviceId,
    Completer<DiscoveredHost?> completer,
  ) async {
    try {
      await for (final ptr in _client.lookup<PtrResourceRecord>(
        ResourceRecordQuery.serverPointer(serviceType),
      )) {
        if (completer.isCompleted) break;

        final txtRecords = await _client
            .lookup<TxtResourceRecord>(
              ResourceRecordQuery.text(ptr.domainName),
            )
            .toList();

        final txtMap = _parseTxtRecords(txtRecords);
        if (txtMap['id'] != deviceId) continue;

        final srvRecords = await _client
            .lookup<SrvResourceRecord>(
              ResourceRecordQuery.service(ptr.domainName),
            )
            .toList();
        if (srvRecords.isEmpty) continue;

        final srv = srvRecords.first;
        final ipRecords = await _client
            .lookup<IPAddressResourceRecord>(
              ResourceRecordQuery.addressIPv4(srv.target),
            )
            .toList();

        if (ipRecords.isEmpty) continue;

        final discovered = DiscoveredHost(
          deviceId: deviceId,
          host: ipRecords.first.address.address,
          port: srv.port,
          discoveredAt: DateTime.now().toUtc(),
          name: txtMap['name'],
        );

        if (!completer.isCompleted) {
          completer.complete(discovered);
        }
        break;
      }
    } catch (_) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
  }

  Map<String, String> _parseTxtRecords(List<TxtResourceRecord> records) {
    final map = <String, String>{};
    for (final record in records) {
      for (final line in record.text.split('\n')) {
        final idx = line.indexOf('=');
        if (idx <= 0) continue;
        final key = line.substring(0, idx).trim();
        final value = line.substring(idx + 1).trim();
        map[key] = value;
      }
    }
    return map;
  }

  @override
  void invalidateCache([String? deviceId]) {
    if (deviceId == null) {
      _cache.clear();
    } else {
      _cache.remove(deviceId);
    }
  }

  @override
  Future<void> dispose() async {
    _cache.clear();
    if (_started) {
      _client.stop();
      _started = false;
    }
  }
}

/// Deterministic in-memory [LanDiscovery] for unit tests and static host hints.
class StaticLanDiscovery implements LanDiscovery {
  /// Creates a [StaticLanDiscovery] with an optional initial [hosts] map.
  StaticLanDiscovery([Map<String, DiscoveredHost>? hosts])
      : _hosts = Map<String, DiscoveredHost>.from(hosts ?? const {});

  final Map<String, DiscoveredHost> _hosts;

  /// Registers or updates a host entry for [deviceId].
  void setHost(DiscoveredHost host) {
    _hosts[host.deviceId] = host;
  }

  @override
  Future<DiscoveredHost?> discoverDevice(
    String deviceId, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    return _hosts[deviceId];
  }

  @override
  void invalidateCache([String? deviceId]) {
    // Static hosts remain registered until explicitly replaced or cleared.
  }

  @override
  Future<void> dispose() async {
    _hosts.clear();
  }
}
