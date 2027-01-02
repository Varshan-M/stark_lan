import 'dart:convert';
import 'dart:io';

import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_cli/stark_lan_cli.dart';
import 'package:test/test.dart';

void main() {
  group('StarkLanProxyServer end-to-end over real pinned TLS', () {
    late HttpServer backend;
    late StarkLanProxyServer proxy;
    late StarkLanCertBundle certBundle;

    setUp(() async {
      backend = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      backend.listen((HttpRequest req) async {
        if (WebSocketTransformer.isUpgradeRequest(req)) {
          final ws = await WebSocketTransformer.upgrade(req);
          ws.listen((msg) => ws.add('echo:$msg'), onDone: ws.close);
          return;
        }
        final authHeader = req.headers.value(HttpHeaders.authorizationHeader);
        final clientHeader = req.headers.value('x-starklan-client');
        final body = await utf8.decoder.bind(req).join();
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, dynamic>{
              'method': req.method,
              'path': req.uri.path,
              'body': body,
              'leakedAuth': authHeader != null,
              'leakedClientHeader': clientHeader != null,
            }),
          );
        await req.response.close();
      });

      certBundle = CertManager.generateSelfSigned();
      proxy = StarkLanProxyServer(
        deviceId: 'stk_test_dev',
        deviceName: 'Test-Laptop',
        targetUri: Uri.parse('http://127.0.0.1:${backend.port}'),
        certBundle: certBundle,
      );
      await proxy.start(bindAddress: InternetAddress.loopbackIPv4, port: 0);
    });

    tearDown(() async {
      await proxy.stop();
      await backend.close(force: true);
    });

    test('rejects non-loopback targetUri by default', () {
      expect(
        () => StarkLanProxyServer(
          deviceId: 'd1',
          deviceName: 'bad',
          targetUri: Uri.parse('http://10.0.0.5:8000'),
          certBundle: certBundle,
        ),
        throwsArgumentError,
      );
    });

    test(
        'rejects tampered certificate fingerprint with StarkLanPinMismatchException',
        () async {
      final session = proxy.createPairingUri(hostHint: '127.0.0.1');
      final tampered = PairingPayload(
        deviceId: 'stk_test_dev',
        certificateFingerprint: '0' * 64,
        oneTimeCode: session.pairingUri.queryParameters['code']!,
        port: proxy.port!,
        hostHint: '127.0.0.1',
      );

      final store = InMemoryCredentialStore();
      final pairingClient = PairingClient(credentialStore: store);

      await expectLater(
        () => pairingClient.pair(tampered, clientName: 'TestPhone'),
        throwsA(isA<StarkLanPinMismatchException>()),
      );
    });

    test(
        'full flow: pair, one-time code enforcement, proxy GET/POST, refresh, revoke',
        () async {
      final store = InMemoryCredentialStore();
      final discovery = StaticLanDiscovery(<String, DiscoveredHost>{
        'stk_test_dev': DiscoveredHost(
          deviceId: 'stk_test_dev',
          host: '127.0.0.1',
          port: proxy.port!,
          discoveredAt: DateTime.now().toUtc(),
        ),
      });

      final pairingClient = PairingClient(
        credentialStore: store,
        discovery: discovery,
      );

      final session = proxy.createPairingUri(hostHint: '127.0.0.1');
      final device = await pairingClient.pairFromUri(
        session.pairingUri.toString(),
        clientName: 'Pixel-9',
      );

      expect(device.deviceId, 'stk_test_dev');
      expect(device.certificateFingerprint, certBundle.sha256Fingerprint);

      // Reusing the same one-time code must fail.
      await expectLater(
        () => pairingClient.pairFromUri(
          session.pairingUri.toString(),
          clientName: 'Attacker',
        ),
        throwsA(isA<StarkLanPairingException>()),
      );

      // Make authenticated GET and POST requests over real pinned TLS.
      final client = StarkLanClient(
        deviceId: 'stk_test_dev',
        credentialStore: store,
        discovery: discovery,
        pairingClient: pairingClient,
      );

      final getResp = await client.get(Uri.parse('/api/health'));
      expect(getResp.statusCode, 200);
      final getJson = jsonDecode(getResp.body) as Map<String, dynamic>;
      expect(getJson['method'], 'GET');
      expect(getJson['path'], '/api/health');
      expect(getJson['leakedAuth'], isFalse);
      expect(getJson['leakedClientHeader'], isFalse);

      final postResp = await client.post(
        Uri.parse('/api/echo'),
        body: 'hello-starklan',
      );
      expect(postResp.statusCode, 200);
      final postJson = jsonDecode(postResp.body) as Map<String, dynamic>;
      expect(postJson['method'], 'POST');
      expect(postJson['body'], 'hello-starklan');

      // Rotate token and verify new token works.
      final rotated =
          await pairingClient.refreshToken(device, host: '127.0.0.1');
      expect(rotated.accessToken, isNot(device.accessToken));
      final afterRefresh = await client.get(Uri.parse('/api/after-refresh'));
      expect(afterRefresh.statusCode, 200);

      // Connect over pinned wss:// WebSocket and verify bidirectional echo.
      final ws = await client.connectWebSocket(Uri.parse('/ws'));
      ws.add('ping-ws');
      final wsReply = await ws.first;
      expect(wsReply, 'echo:ping-ws');
      await ws.close();

      // Revoke client and verify access is blocked (401 -> refresh also fails -> StarkLanUnauthorizedException).
      expect(proxy.registry.revokeClient(device.clientId), isTrue);
      await expectLater(
        () => client.get(Uri.parse('/api/revoked')),
        throwsA(isA<StarkLanUnauthorizedException>()),
      );

      client.close();
      await discovery.dispose();
    });

    test('enforces PIN rate limiting after 5 failed attempts', () async {
      proxy.createPairingUri(hostHint: '127.0.0.1');
      final store = InMemoryCredentialStore();
      final pairingClient = PairingClient(credentialStore: store);

      for (var i = 0; i < 5; i++) {
        await expectLater(
          () => pairingClient.pair(
            PairingPayload(
              deviceId: 'stk_test_dev',
              certificateFingerprint: certBundle.sha256Fingerprint,
              oneTimeCode: '00000$i',
              port: proxy.port!,
              hostHint: '127.0.0.1',
            ),
            clientName: 'BruteForcer',
          ),
          throwsA(isA<StarkLanPairingException>()),
        );
      }

      // 6th attempt must trigger 429 rate limit.
      await expectLater(
        () => pairingClient.pair(
          PairingPayload(
            deviceId: 'stk_test_dev',
            certificateFingerprint: certBundle.sha256Fingerprint,
            oneTimeCode: '999999',
            port: proxy.port!,
            hostHint: '127.0.0.1',
          ),
          clientName: 'BruteForcer',
        ),
        throwsA(isA<StarkLanRateLimitedException>()),
      );
    });

    test('MdnsAdvertiser builds valid DNS-SD announcement packet', () {
      final advertiser = MdnsAdvertiser(
        deviceId: 'stk_test_dev',
        deviceName: 'Test-Laptop',
        hostIp: '192.168.1.50',
        port: 8443,
      );
      final packet = advertiser.buildAnnouncementPacket();
      // Header (12 bytes) + PTR/SRV/TXT/A records
      expect(packet.length, greaterThan(60));
      // Response + Authoritative flag (0x84, 0x00) and 4 answers
      expect(packet[2], 0x84);
      expect(packet[7], 4);
    });
  });
}
