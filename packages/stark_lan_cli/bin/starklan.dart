import 'dart:io';
import 'dart:math';

import 'package:args/args.dart';
import 'package:qr/qr.dart';
import 'package:stark_lan_cli/stark_lan_cli.dart';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addCommand(
      'expose',
      ArgParser()
        ..addOption(
          'target',
          abbr: 't',
          defaultsTo: 'http://127.0.0.1:8000',
          help: 'Local HTTP service URL to expose securely on the LAN.',
        )
        ..addOption(
          'port',
          abbr: 'p',
          defaultsTo: '8443',
          help: 'TLS port for the StarkLAN proxy.',
        )
        ..addOption(
          'name',
          abbr: 'n',
          defaultsTo: Platform.localHostname,
          help: 'Human-readable device name shown during pairing.',
        )
        ..addOption(
          'host',
          help: 'Optional LAN IPv4 address override for the pairing URI.',
        )
        ..addOption(
          'ttl',
          defaultsTo: '300',
          help: 'Pairing code/PIN validity in seconds (default: 300).',
        )
        ..addFlag(
          'qr',
          defaultsTo: true,
          help: 'Print a compact QR code in the terminal.',
        ),
    )
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Show usage.');

  final results = parser.parse(arguments);
  if (results['help'] == true || results.command == null) {
    stdout.writeln('StarkLAN CLI — Secure Local Network Reverse Proxy');
    stdout.writeln(parser.usage);
    stdout.writeln(
        '\nCommands:\n  expose    Expose a local HTTP service over pinned TLS');
    return;
  }

  if (results.command!.name == 'expose') {
    final cmd = results.command!;
    final targetUri = Uri.parse(cmd['target'] as String);
    final port = int.parse(cmd['port'] as String);
    final name = cmd['name'] as String;
    final ttlSeconds = int.parse(cmd['ttl'] as String);

    final deviceId = _generateDeviceId();
    final detectedIps = await _detectLanIpv4Addresses();
    final hostOverride = cmd['host'] as String?;
    final lanIp = (hostOverride != null && hostOverride.isNotEmpty)
        ? hostOverride
        : (detectedIps.isNotEmpty ? detectedIps.first : null);
    final sans = <String>{
      'localhost',
      '127.0.0.1',
      ...detectedIps,
      if (lanIp != null) lanIp,
    }.toList();

    final certBundle = CertManager.generateSelfSigned(
      commonName: '$name.starklan.local',
      subjectAlternativeNames: sans,
    );

    final proxy = StarkLanProxyServer(
      deviceId: deviceId,
      deviceName: name,
      targetUri: targetUri,
      certBundle: certBundle,
      registry: PairingRegistry(pairingTtl: Duration(seconds: ttlSeconds)),
    );

    final boundPort = await proxy.start(port: port);
    final pairing = proxy.createPairingUri(hostHint: lanIp);

    MdnsAdvertiser? mdns;
    if (lanIp != null) {
      mdns = MdnsAdvertiser(
        deviceId: deviceId,
        deviceName: name,
        hostIp: lanIp,
        port: boundPort,
      );
      await mdns.start();
    }

    stdout.writeln('=== StarkLAN Proxy Active ===');
    stdout.writeln('Device Name : $name ($deviceId)');
    stdout.writeln('Target      : $targetUri');
    stdout.writeln('TLS Port    : $boundPort');
    if (lanIp != null) {
      stdout.writeln('LAN Address : https://$lanIp:$boundPort');
    }
    stdout.writeln('Fingerprint : ${certBundle.sha256Fingerprint}');
    stdout.writeln(
        'Pairing PIN : ${pairing.pin} (expires ${pairing.expiresAt.toLocal()})');
    stdout.writeln('Pairing URI : ${pairing.pairingUri}\n');
    if (cmd['qr'] as bool) {
      _printAsciiQr(pairing.pairingUri.toString());
    }
    stdout.writeln('\nPress Ctrl+C to stop.');

    await ProcessSignal.sigint.watch().first;
    await mdns?.stop();
    await proxy.stop();
  }
}

String _generateDeviceId() {
  final random = Random.secure();
  final bytes = List<int>.generate(8, (_) => random.nextInt(256));
  return 'stk_${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
}

Future<List<String>> _detectLanIpv4Addresses() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLoopback: false,
  );

  bool isVirtual(String name, String ip) {
    final lower = name.toLowerCase();
    if (lower.contains('vethernet') ||
        lower.contains('virtual') ||
        lower.contains('vbox') ||
        lower.contains('vmware') ||
        lower.contains('docker') ||
        lower.contains('wsl') ||
        lower.contains('hyper-v') ||
        lower.contains('tailscale') ||
        lower.contains('zerotier')) {
      return true;
    }
    if (ip.startsWith('192.168.56.') || ip.startsWith('169.254.')) {
      return true;
    }
    return false;
  }

  int priority(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('wi-fi') ||
        lower.contains('wifi') ||
        lower.contains('wlan')) {
      return 0;
    }
    if (lower == 'en0' || lower == 'eth0' || lower == 'ethernet') {
      return 1;
    }
    return 2;
  }

  final candidates = <({int prio, String ip})>[];
  for (final iface in interfaces) {
    for (final addr in iface.addresses) {
      if (addr.isLoopback) continue;
      if (isVirtual(iface.name, addr.address)) continue;
      candidates.add((prio: priority(iface.name), ip: addr.address));
    }
  }
  candidates.sort((a, b) => a.prio.compareTo(b.prio));
  return candidates.map((c) => c.ip).toList();
}

void _printAsciiQr(String data) {
  final qrCode = QrCode.fromData(
    data: data,
    errorCorrectLevel: QrErrorCorrectLevel.L,
  );
  final qrImage = QrImage(qrCode);
  final count = qrImage.moduleCount;

  // Render 2 vertical QR rows per terminal line using Unicode half-blocks
  // with zero extra border padding for the most compact terminal footprint.
  for (var y = 0; y < count; y += 2) {
    final row = StringBuffer(' ');
    for (var x = 0; x < count; x++) {
      final topDark = qrImage.isDark(y, x);
      final bottomDark = (y + 1) < count && qrImage.isDark(y + 1, x);

      if (topDark && bottomDark) {
        row.write('█');
      } else if (topDark) {
        row.write('▀');
      } else if (bottomDark) {
        row.write('▄');
      } else {
        row.write(' ');
      }
    }
    stdout.writeln(row.toString());
  }
}
