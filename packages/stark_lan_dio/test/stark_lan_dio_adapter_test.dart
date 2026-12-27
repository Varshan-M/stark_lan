import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_dio/stark_lan_dio.dart';
import 'package:test/test.dart';

void main() {
  const validFp =
      '9f4a221100bcdeff1234567890abcdef1234567890abcdef1234567890abcd08';

  group('StarkLanDioAdapter', () {
    test('forwards Dio GET and POST through StarkLanClient with auth headers',
        () async {
      final store = InMemoryCredentialStore();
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
          lastKnownHost: '192.168.1.20',
        ),
      );

      final discovery = StaticLanDiscovery(<String, DiscoveredHost>{
        'dev-1': DiscoveredHost(
          deviceId: 'dev-1',
          host: '192.168.1.20',
          port: 8443,
          discoveredAt: DateTime.utc(2026, 1, 1),
        ),
      });

      final starkClient = StarkLanClient(
        deviceId: 'dev-1',
        credentialStore: store,
        discovery: discovery,
        pinnedClientFactory: (fp, {onPinMismatch}) => MockClient((req) async {
          expect(req.headers['Authorization'], 'Bearer acc-1');
          expect(req.headers['X-StarkLAN-Client'], 'client-1');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'method': req.method,
              'path': req.url.path,
              'body': req.body,
            }),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }),
      );

      final dio = Dio()..httpClientAdapter = StarkLanDioAdapter(starkClient);

      final getResp = await dio.get<Map<String, dynamic>>('/api/ping');
      expect(getResp.statusCode, 200);
      expect(getResp.data?['method'], 'GET');
      expect(getResp.data?['path'], '/api/ping');

      final postResp = await dio.post<Map<String, dynamic>>(
        '/api/echo',
        data: <String, dynamic>{'msg': 'hello'},
      );
      expect(postResp.statusCode, 200);
      expect(postResp.data?['method'], 'POST');
      expect(postResp.data?['body'], '{"msg":"hello"}');

      dio.close();
    });
  });
}
