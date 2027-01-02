import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_ui/stark_lan_ui.dart';

class _AndroidMulticastLock implements MulticastLockHandler {
  static const _channel = MethodChannel('dev.starklan/multicast_lock');

  @override
  Future<void> acquire() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('acquire');
    } on MissingPluginException {
      // Ignored in widget tests or when channel is not registered.
    }
  }

  @override
  Future<void> release() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('release');
    } on MissingPluginException {
      // Ignored in widget tests or when channel is not registered.
    }
  }
}

void main() {
  runApp(const StarkLanExampleApp());
}

/// Example Flutter application demonstrating `stark_lan` + `stark_lan_ui`.
class StarkLanExampleApp extends StatelessWidget {
  const StarkLanExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StarkLAN Example',
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: const StarkLanHomePage(),
    );
  }
}

class StarkLanHomePage extends StatefulWidget {
  const StarkLanHomePage({super.key});

  @override
  State<StarkLanHomePage> createState() => _StarkLanHomePageState();
}

class _StarkLanHomePageState extends State<StarkLanHomePage>
    with WidgetsBindingObserver {
  final _pathController = TextEditingController(text: '/');

  final _credentialStore = InMemoryCredentialStore();
  final _discovery = MdnsLanDiscovery(multicastLock: _AndroidMulticastLock());
  late final PairingClient _pairingClient;

  StarkLanClient? _client;
  PairedDevice? _pairedDevice;
  String _output = 'Run `starklan expose` on your laptop and tap "Pair Device" '
      'to connect via URI or 6-digit PIN.';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pairingClient = PairingClient(
      credentialStore: _credentialStore,
      discovery: _discovery,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _client?.notifyNetworkChanged();
    }
  }

  Future<String?> _scanQrCode() async {
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const _QrScannerPage(),
      ),
    );
  }

  Future<void> _openPairingSheet() async {
    final device = await showStarkLanPairingSheet(
      context,
      pairingClient: _pairingClient,
      clientName: 'StarkLAN Example App',
      onScanQr: _scanQrCode,
    );
    if (device == null || !mounted) return;

    _client?.close();
    final client = StarkLanClient(
      deviceId: device.deviceId,
      credentialStore: _credentialStore,
      discovery: _discovery,
      pairingClient: _pairingClient,
    );

    setState(() {
      _pairedDevice = device;
      _client = client;
      _output = 'Paired with ${device.name} (${device.deviceId})\n'
          'Pinned SHA-256: ${device.certificateFingerprint}';
    });
  }

  Future<void> _sendGet() async {
    final client = _client;
    if (client == null) return;

    setState(() {
      _busy = true;
      _output = 'Sending pinned HTTPS request...';
    });

    try {
      final path = _pathController.text.trim();
      final response = await client.get(Uri.parse(path.isEmpty ? '/' : path));
      setState(() {
        _output = 'HTTP ${response.statusCode}\n\n${response.body}';
      });
    } on StarkLanException catch (e) {
      setState(() => _output = 'Request error: ${e.message}');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _client?.close();
    _discovery.dispose();
    _pathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('StarkLAN Demo')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StarkLanStatusBadge(
              connectionStateStream:
                  _client?.connectionState ?? const Stream.empty(),
              initialState:
                  _client?.currentState ?? StarkLanConnectionState.disconnected,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _openPairingSheet,
            icon: const Icon(Icons.qr_code_2),
            label: const Text('Pair Device'),
          ),
          if (_pairedDevice != null) ...[
            const Divider(height: 32),
            TextField(
              controller: _pathController,
              decoration: const InputDecoration(
                labelText: 'Local Endpoint Path',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _sendGet,
              icon: const Icon(Icons.send),
              label: const Text('Send Pinned GET'),
            ),
          ],
          const SizedBox(height: 16),
          SelectableText(
            _output,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _QrScannerPage extends StatefulWidget {
  const _QrScannerPage();

  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan StarkLAN QR')),
      body: MobileScanner(
        onDetect: (capture) {
          if (_handled) return;
          for (final barcode in capture.barcodes) {
            final value = barcode.rawValue;
            if (value != null && value.startsWith('starklan://pair')) {
              _handled = true;
              Navigator.of(context).pop(value);
              break;
            }
          }
        },
      ),
    );
  }
}
