import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:test/test.dart';

void main() {
  const validFp =
      '9f4a221100bcdeff1234567890abcdef1234567890abcdef1234567890abcd08';

  group('PairingClient', () {
    test('pairFromUri exchanges one-time code and stores PairedDevice',
        () async {
      final store = InMemoryCredentialStore();
      final discovery = StaticLanDiscovery(<String, DiscoveredHost>{
        'dev-1': DiscoveredHost(
          deviceId: 'dev-1',
          host: '192.168.1.50',
          port: 8443,
          discoveredAt: DateTime.utc(2026, 1, 1),
        ),
      });

      final pairingClient = PairingClient(
        credentialStore: store,
        discovery: discovery,
        clientFactory: (fp, {onPinMismatch}) => MockClient((request) async {
          expect(request.url.toString(),
              'https://192.168.1.50:8443/__starklan/pair');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['pairingCode'], 'otp-999');
          expect(body['clientName'], 'Pixel-9');

          return http.Response(
            jsonEncode(<String, dynamic>{
              'clientId': 'client-abc',
              'accessToken': 'acc-1',
              'refreshToken': 'ref-1',
              'deviceName': 'Varshan-Laptop',
            }),
            200,
          );
        }),
      );

      final device = await pairingClient.pairFromUri(
        'starklan://pair?v=1&id=dev-1&fp=$validFp&code=otp-999&port=8443',
        clientName: 'Pixel-9',
      );

      expect(device.deviceId, 'dev-1');
      expect(device.name, 'Varshan-Laptop');
      expect(device.clientId, 'client-abc');
      expect(device.accessToken, 'acc-1');
      expect(await store.getDevice('dev-1'), isNotNull);
    });

    test('throws StarkLanRateLimitedException on HTTP 429', () async {
      final store = InMemoryCredentialStore();
      final pairingClient = PairingClient(
        credentialStore: store,
        clientFactory: (fp, {onPinMismatch}) => MockClient(
          (_) async => http.Response(
            'rate limited',
            429,
            headers: const {'retry-after': '30'},
          ),
        ),
      );

      await expectLater(
        () => pairingClient.pairFromUri(
          'starklan://pair?v=1&id=dev-1&fp=$validFp&code=123456&port=8443&host=192.168.1.10',
          clientName: 'Phone',
        ),
        throwsA(
          isA<StarkLanRateLimitedException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 30),
          ),
        ),
      );
    });

    test('throws StarkLanPairingException on HTTP 410 expired code', () async {
      final store = InMemoryCredentialStore();
      final pairingClient = PairingClient(
        credentialStore: store,
        clientFactory: (fp, {onPinMismatch}) => MockClient(
          (_) async => http.Response('expired', 410),
        ),
      );

      await expectLater(
        () => pairingClient.pairFromUri(
          'starklan://pair?v=1&id=dev-1&fp=$validFp&code=old&port=8443&host=192.168.1.10',
          clientName: 'Phone',
        ),
        throwsA(isA<StarkLanPairingException>()),
      );
    });

    test('throws StarkLanPinMismatchException when TLS pin fails', () async {
      final store = InMemoryCredentialStore();
      final pairingClient = PairingClient(
        credentialStore: store,
        clientFactory: (fp, {onPinMismatch}) => MockClient((_) async {
          onPinMismatch?.call(validFp, '0' * 64);
          throw const HandshakeException('Certificate verify failed');
        }),
      );

      await expectLater(
        () => pairingClient.pairFromUri(
          'starklan://pair?v=1&id=dev-1&fp=$validFp&code=otp&port=8443&host=192.168.1.10',
          clientName: 'Phone',
        ),
        throwsA(isA<StarkLanPinMismatchException>()),
      );
    });

    test('refreshToken rotates and persists new tokens', () async {
      final store = InMemoryCredentialStore();
      final initial = PairedDevice(
        deviceId: 'dev-1',
        name: 'Laptop',
        certificateFingerprint: validFp,
        clientId: 'c1',
        accessToken: 'old-acc',
        refreshToken: 'old-ref',
        port: 8443,
        pairedAt: DateTime.utc(2026, 1, 1),
      );
      await store.saveDevice(initial);

      final pairingClient = PairingClient(
        credentialStore: store,
        clientFactory: (fp, {onPinMismatch}) => MockClient((request) async {
          expect(
            request.url.toString(),
            'https://192.168.1.10:8443/__starklan/token/refresh',
          );
          return http.Response(
            jsonEncode(<String, dynamic>{
              'accessToken': 'new-acc',
              'refreshToken': 'new-ref',
            }),
            200,
          );
        }),
      );

      final updated = await pairingClient.refreshToken(
        initial,
        host: '192.168.1.10',
      );
      expect(updated.accessToken, 'new-acc');
      expect(updated.refreshToken, 'new-ref');
      expect((await store.getDevice('dev-1'))?.accessToken, 'new-acc');
    });

    test('pairWithPin pairs using 6-digit PIN and server-returned deviceId',
        () async {
      final store = InMemoryCredentialStore();
      final pairingClient = PairingClient(
        credentialStore: store,
        clientFactory: (fp, {onPinMismatch}) => MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['pairingCode'], '417513');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'deviceId': 'stk_server_1',
              'deviceName': 'My-Desktop',
              'clientId': 'cli_1',
              'accessToken': 'acc-pin',
              'refreshToken': 'ref-pin',
            }),
            200,
          );
        }),
      );

      final device = await pairingClient.pairWithPin(
        host: '192.168.1.30',
        port: 8443,
        pin: '417513',
        expectedFingerprint: validFp,
        clientName: 'TV App',
      );

      expect(device.deviceId, 'stk_server_1');
      expect(device.name, 'My-Desktop');
      expect((await store.getDevice('stk_server_1'))?.accessToken, 'acc-pin');
    });
  });
}
