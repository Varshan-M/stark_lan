import 'dart:async';

import 'package:stark_lan/stark_lan.dart';

/// Minimal StarkLAN example demonstrating pairing, pinned HTTPS requests,
/// connection state streaming, and safe optional cloud fallback.
Future<void> main() async {
  final store = InMemoryCredentialStore();
  final discovery = MdnsLanDiscovery();
  final pairingClient = PairingClient(
    credentialStore: store,
    discovery: discovery,
  );

  // Replace with the starklan://pair URI printed by `starklan expose`.
  const scannedQrUri =
      'starklan://pair?v=1&id=stk_demo&fp=9f4a221100bcdeff1234567890abcdef1234567890abcdef1234567890abcd08&code=one-time-code&port=8443&host=127.0.0.1';

  try {
    final device = await pairingClient.pairFromUri(
      scannedQrUri,
      clientName: 'Example Client',
    );

    final client = StarkLanClient(
      deviceId: device.deviceId,
      credentialStore: store,
      discovery: discovery,
      pairingClient: pairingClient,
      cloudFallbackPolicy: CloudFallbackPolicy(
        cloudFallbackUri: Uri.parse('https://api.example.com'),
        allowByDefault: true,
        sensitivePathPrefixes: const <String>['/local-secrets'],
      ),
    );

    final sub = client.connectionState.listen((state) {
      // Handle state transitions (discovering, connectedLocal, connectedCloud, etc.)
      assert(state.name.isNotEmpty);
    });

    final response = await client.get(Uri.parse('/health'));
    assert(response.statusCode >= 200);

    await sub.cancel();
    client.close();
  } on StarkLanException catch (e) {
    // Handle pairing, pin mismatch, rate limit, or unavailability errors.
    assert(e.message.isNotEmpty);
  } finally {
    await discovery.dispose();
  }
}
