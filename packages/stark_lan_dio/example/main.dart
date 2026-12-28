import 'package:dio/dio.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_dio/stark_lan_dio.dart';

/// Minimal example wiring [StarkLanClient] into [Dio] via [StarkLanDioAdapter].
Future<void> main() async {
  final store = InMemoryCredentialStore();
  final discovery = MdnsLanDiscovery();
  final pairingClient = PairingClient(
    credentialStore: store,
    discovery: discovery,
  );

  const scannedQrUri =
      'starklan://pair?v=1&id=stk_demo&fp=9f4a221100bcdeff1234567890abcdef1234567890abcdef1234567890abcd08&code=one-time-code&port=8443&host=127.0.0.1';

  try {
    final device = await pairingClient.pairFromUri(
      scannedQrUri,
      clientName: 'Dio Example Client',
    );

    final starkClient = StarkLanClient(
      deviceId: device.deviceId,
      credentialStore: store,
      discovery: discovery,
      pairingClient: pairingClient,
    );

    final dio = Dio()..httpClientAdapter = StarkLanDioAdapter(starkClient);
    final response = await dio.get<String>('/health');
    assert(response.statusCode == 200);
    dio.close();
  } on StarkLanException catch (e) {
    assert(e.message.isNotEmpty);
  } finally {
    await discovery.dispose();
  }
}
