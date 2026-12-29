import 'dart:io';

import 'package:multicast_dns/multicast_dns.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:test/test.dart';

class _RecordingMulticastLock implements MulticastLockHandler {
  int acquires = 0;
  int releases = 0;

  @override
  Future<void> acquire() async {
    acquires++;
  }

  @override
  Future<void> release() async {
    releases++;
  }
}

class _FailingMdnsClient extends MDnsClient {
  @override
  Future<void> start({
    InternetAddress? listenAddress,
    Future<Iterable<NetworkInterface>> Function(InternetAddressType)?
        interfacesFactory,
    int mDnsPort = 5353,
    InternetAddress? mDnsAddress,
    Function? onError,
  }) async {
    throw StateError('Socket unavailable');
  }
}

void main() {
  group('MdnsLanDiscovery MulticastLockHandler', () {
    test('acquires and releases multicast lock even when discovery throws',
        () async {
      final lock = _RecordingMulticastLock();
      final discovery = MdnsLanDiscovery(
        client: _FailingMdnsClient(),
        multicastLock: lock,
      );

      await expectLater(
        () => discovery.discoverDevice(
          'dev-1',
          timeout: const Duration(milliseconds: 50),
        ),
        throwsStateError,
      );

      expect(lock.acquires, 1);
      expect(lock.releases, 1);
    });
  });
}
