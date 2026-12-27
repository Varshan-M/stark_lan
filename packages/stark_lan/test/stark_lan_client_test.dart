import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:test/test.dart';

void main() {
  const validFp =
      '9f4a221100bcdeff1234567890abcdef1234567890abcdef1234567890abcd08';

  PairedDevice makeDevice({String host = '192.168.1.20'}) => PairedDevice(
        deviceId: 'dev-1',
        name: 'Laptop',
        certificateFingerprint: validFp,
        clientId: 'client-1',
        accessToken: 'acc-1',
        refreshToken: 'ref-1',
        port: 8443,
        pairedAt: DateTime.utc(2026, 1, 1),
        lastKnownHost: host,
      );

  group('StarkLanClient', () {
    test('routes local request with auth headers and updates connection state',
        () async {
      final store = InMemoryCredentialStore();
      await store.saveDevice(makeDevice());
      final discovery = StaticLanDiscovery(<String, DiscoveredHost>{
        'dev-1': DiscoveredHost(
          deviceId: 'dev-1',
          host: '192.168.1.20',
          port: 8443,
          discoveredAt: DateTime.utc(2026, 1, 1),
        ),
      });

      final client = StarkLanClient(
        deviceId: 'dev-1',
        credentialStore: store,
        discovery: discovery,
        pinnedClientFactory: (fp, {onPinMismatch}) => MockClient((req) async {
          expect(req.url.toString(), 'https://192.168.1.20:8443/api/ping');
          expect(req.headers['Authorization'], 'Bearer acc-1');
          expect(req.headers['X-StarkLAN-Client'], 'client-1');
          return http.Response('{"ok":true}', 200);
        }),
      );

      final states = <StarkLanConnectionState>[];
      final sub = client.connectionState.listen(states.add);

      final resp = await client.get(Uri.parse('/api/ping'));
      expect(resp.statusCode, 200);
      await Future<void>.delayed(Duration.zero);
      expect(client.currentState, StarkLanConnectionState.connectedLocal);
      expect(
        states,
        containsAllInOrder(<StarkLanConnectionState>[
          StarkLanConnectionState.discovering,
          StarkLanConnectionState.connectedLocal,
        ]),
      );

      await sub.cancel();
      client.close();
    });

    test('refreshes token on 401 and retries request once', () async {
      final store = InMemoryCredentialStore();
      await store.saveDevice(makeDevice());
      final discovery = StaticLanDiscovery(<String, DiscoveredHost>{
        'dev-1': DiscoveredHost(
          deviceId: 'dev-1',
          host: '192.168.1.20',
          port: 8443,
          discoveredAt: DateTime.utc(2026, 1, 1),
        ),
      });

      final client = StarkLanClient(
        deviceId: 'dev-1',
        credentialStore: store,
        discovery: discovery,
        pinnedClientFactory: (fp, {onPinMismatch}) => MockClient((req) async {
          if (req.url.path == '/__starklan/token/refresh') {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'accessToken': 'acc-2',
                'refreshToken': 'ref-2',
              }),
              200,
            );
          }
          if (req.headers['Authorization'] == 'Bearer acc-1') {
            return http.Response('expired', 401);
          }
          expect(req.headers['Authorization'], 'Bearer acc-2');
          return http.Response('{"ok":true}', 200);
        }),
      );

      final resp = await client.get(Uri.parse('/api/data'));
      expect(resp.statusCode, 200);
      expect((await store.getDevice('dev-1'))?.accessToken, 'acc-2');
      client.close();
    });

    test('falls back to cloud for allowed GET when local is unreachable',
        () async {
      final store = InMemoryCredentialStore();
      await store.saveDevice(makeDevice(host: ''));
      // Empty host and no discovery result -> local unavailable.
      final discovery = StaticLanDiscovery();

      final client = StarkLanClient(
        deviceId: 'dev-1',
        credentialStore: store,
        discovery: StaticLanDiscovery(),
        cloudFallbackPolicy: CloudFallbackPolicy(
          cloudFallbackUri: Uri.parse('https://cloud.example.com'),
          allowByDefault: true,
          sensitivePathPrefixes: const ['/local-secret'],
        ),
        cloudClient: MockClient((req) async {
          expect(req.url.toString(), 'https://cloud.example.com/api/status');
          return http.Response('{"source":"cloud"}', 200);
        }),
      );
      await store.saveDevice(
        PairedDevice(
          deviceId: 'dev-1',
          name: 'Laptop',
          certificateFingerprint: validFp,
          clientId: 'client-1',
          accessToken: 'acc-1',
          refreshToken: 'ref-1',
          port: 8443,
          pairedAt: DateTime.utc(2026, 1, 1),
        ),
      );

      final resp = await client.get(Uri.parse('/api/status'));
      expect(resp.statusCode, 200);
      expect(client.currentState, StarkLanConnectionState.connectedCloud);

      // Sensitive path must never go to cloud.
      await expectLater(
        () => client.get(Uri.parse('/local-secret/key')),
        throwsA(isA<StarkLanUnavailableException>()),
      );

      // Non-idempotent POST must never silently fall back to cloud.
      await expectLater(
        () => client.post(Uri.parse('/api/submit'), body: '{}'),
        throwsA(isA<StarkLanUnavailableException>()),
      );

      await discovery.dispose();
      client.close();
    });

    test('throws StarkLanRequestAmbiguousException when local POST drops',
        () async {
      final store = InMemoryCredentialStore();
      await store.saveDevice(makeDevice());
      final discovery = StaticLanDiscovery(<String, DiscoveredHost>{
        'dev-1': DiscoveredHost(
          deviceId: 'dev-1',
          host: '192.168.1.20',
          port: 8443,
          discoveredAt: DateTime.utc(2026, 1, 1),
        ),
      });

      final client = StarkLanClient(
        deviceId: 'dev-1',
        credentialStore: store,
        discovery: discovery,
        cloudFallbackPolicy: CloudFallbackPolicy(
          cloudFallbackUri: Uri.parse('https://cloud.example.com'),
          allowByDefault: true,
        ),
        pinnedClientFactory: (fp, {onPinMismatch}) => MockClient((_) async {
          throw const SocketException('Connection reset by peer');
        }),
      );

      await expectLater(
        () => client.post(Uri.parse('/api/order'), body: '{}'),
        throwsA(isA<StarkLanRequestAmbiguousException>()),
      );

      client.close();
    });
  });
}
