import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stark_lan/stark_lan.dart';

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

/// Example Flutter application demonstrating StarkLAN pairing, connection
/// status streaming, and pinned local HTTPS requests.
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
  final _uriController = TextEditingController();
  final _pathController = TextEditingController(text: '/');

  final _credentialStore = InMemoryCredentialStore();
  final _discovery = MdnsLanDiscovery(multicastLock: _AndroidMulticastLock());
  late final PairingClient _pairingClient;

  StarkLanClient? _client;
  StreamSubscription<StarkLanConnectionState>? _stateSub;
  StarkLanConnectionState _connectionState =
      StarkLanConnectionState.disconnected;

  PairedDevice? _pairedDevice;
  String _output = 'Run `starklan expose` on your laptop and paste the '
      'starklan://pair URI above to connect.';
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

  Future<void> _pair() async {
    final raw = _uriController.text.trim();
    if (raw.isEmpty) return;

    setState(() {
      _busy = true;
      _output = 'Pairing over pinned TLS...';
    });

    try {
      final device = await _pairingClient.pairFromUri(
        raw,
        clientName: 'StarkLAN Example App',
      );
      await _stateSub?.cancel();
      _client?.close();

      final client = StarkLanClient(
        deviceId: device.deviceId,
        credentialStore: _credentialStore,
        discovery: _discovery,
        pairingClient: _pairingClient,
      );

      _stateSub = client.connectionState.listen((next) {
        if (mounted) {
          setState(() => _connectionState = next);
        }
      });

      setState(() {
        _pairedDevice = device;
        _client = client;
        _output = 'Paired with ${device.name} (${device.deviceId})\n'
            'Pinned SHA-256: ${device.certificateFingerprint}';
      });
    } on StarkLanException catch (e) {
      setState(() => _output = 'Pairing error: ${e.message}');
    } finally {
      setState(() => _busy = false);
    }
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
    _stateSub?.cancel();
    _client?.close();
    _discovery.dispose();
    _uriController.dispose();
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
          Chip(
            label: Text('Status: ${_connectionState.name}'),
            avatar: Icon(
              _connectionState == StarkLanConnectionState.connectedLocal
                  ? Icons.lock
                  : Icons.wifi_find,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _uriController,
            decoration: const InputDecoration(
              labelText: 'starklan://pair URI',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _pair,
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
