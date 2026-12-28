import 'dart:io';

import 'package:stark_lan_cli/stark_lan_cli.dart';

/// Programmatic example showing how to start [StarkLanProxyServer] in front of
/// a local HTTP service and print a one-time pairing URI and PIN.
Future<void> main() async {
  final certBundle = CertManager.generateSelfSigned(
    commonName: 'example.starklan.local',
  );

  final proxy = StarkLanProxyServer(
    deviceId: 'stk_example_host',
    deviceName: 'Example-Host',
    targetUri: Uri.parse('http://127.0.0.1:8000'),
    certBundle: certBundle,
  );

  final port = await proxy.start(
    bindAddress: InternetAddress.loopbackIPv4,
    port: 0,
  );
  final pairing = proxy.createPairingUri(hostHint: '127.0.0.1');

  stdout.writeln('Listening on https://127.0.0.1:$port');
  stdout.writeln('Pairing URI: ${pairing.pairingUri}');
  stdout.writeln('Pairing PIN: ${pairing.pin}');

  await proxy.stop();
}
