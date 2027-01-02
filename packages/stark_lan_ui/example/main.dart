import 'package:flutter/material.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_ui/stark_lan_ui.dart';

void main() {
  runApp(const _ExampleApp());
}

class _ExampleApp extends StatefulWidget {
  const _ExampleApp();

  @override
  State<_ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<_ExampleApp> {
  final _store = InMemoryCredentialStore();
  final _discovery = MdnsLanDiscovery();
  late final _pairingClient = PairingClient(
    credentialStore: _store,
    discovery: _discovery,
  );
  StarkLanClient? _client;

  @override
  void dispose() {
    _client?.close();
    _discovery.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('StarkLAN UI Example')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StarkLanStatusBadge(
                connectionStateStream:
                    _client?.connectionState ?? const Stream.empty(),
                initialState: _client?.currentState ??
                    StarkLanConnectionState.disconnected,
              ),
              const SizedBox(height: 16),
              Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () async {
                    final device = await showStarkLanPairingSheet(
                      ctx,
                      pairingClient: _pairingClient,
                      clientName: 'Example UI App',
                    );
                    if (device != null && mounted) {
                      setState(() {
                        _client?.close();
                        _client = StarkLanClient(
                          deviceId: device.deviceId,
                          credentialStore: _store,
                          discovery: _discovery,
                          pairingClient: _pairingClient,
                        );
                      });
                    }
                  },
                  child: const Text('Pair Device'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
