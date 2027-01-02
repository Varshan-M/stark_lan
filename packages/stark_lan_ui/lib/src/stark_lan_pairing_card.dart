import 'package:flutter/material.dart';
import 'package:stark_lan/stark_lan.dart';

/// Drop-in Material 3 pairing widget supporting both `starklan://pair` URI
/// (with optional QR scanner callback) and 6-digit PIN pairing.
class StarkLanPairingCard extends StatefulWidget {
  /// Creates a [StarkLanPairingCard].
  const StarkLanPairingCard({
    super.key,
    required this.pairingClient,
    required this.clientName,
    this.onPaired,
    this.onScanQr,
    this.showPinTab = false,
  });

  /// [PairingClient] used to execute the handshake.
  final PairingClient pairingClient;

  /// Human-readable name identifying this client device to the host.
  final String clientName;

  /// Called when pairing succeeds with the resulting [PairedDevice].
  final ValueChanged<PairedDevice>? onPaired;

  /// Optional callback to launch a QR scanner and return the scanned URI.
  final Future<String?> Function()? onScanQr;

  /// Whether to show the 6-digit PIN + manual SHA-256 tab.
  final bool showPinTab;

  @override
  State<StarkLanPairingCard> createState() => _StarkLanPairingCardState();
}

class _StarkLanPairingCardState extends State<StarkLanPairingCard> {
  final _uriController = TextEditingController();
  final _hostController = TextEditingController();
  final _portController = TextEditingController(text: '8443');
  final _pinController = TextEditingController();
  final _fpController = TextEditingController();

  bool _usePinMode = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _uriController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _pinController.dispose();
    _fpController.dispose();
    super.dispose();
  }

  Future<void> _scanQr() async {
    final scanner = widget.onScanQr;
    if (scanner == null) return;
    final scanned = await scanner();
    if (scanned != null && scanned.trim().isNotEmpty && mounted) {
      _uriController.text = scanned.trim();
      await _submit();
    }
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final PairedDevice device;
      if (_usePinMode) {
        final port = int.tryParse(_portController.text.trim()) ?? 8443;
        device = await widget.pairingClient.pairWithPin(
          host: _hostController.text.trim(),
          port: port,
          pin: _pinController.text.trim(),
          expectedFingerprint: _fpController.text.trim(),
          clientName: widget.clientName,
        );
      } else {
        device = await widget.pairingClient.pairFromUri(
          _uriController.text.trim(),
          clientName: widget.clientName,
        );
      }
      widget.onPaired?.call(device);
    } on StarkLanException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showPinTab) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('QR / URI'),
                    icon: Icon(Icons.qr_code_2),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('6-Digit PIN'),
                    icon: Icon(Icons.pin),
                  ),
                ],
                selected: <bool>{_usePinMode},
                onSelectionChanged: (selection) {
                  setState(() {
                    _usePinMode = selection.first;
                    _error = null;
                  });
                },
              ),
              const SizedBox(height: 16),
            ],
            if (!_usePinMode) ...[
              TextField(
                controller: _uriController,
                decoration: const InputDecoration(
                  labelText: 'starklan://pair URI',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              if (widget.onScanQr != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _scanQr,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan QR Code'),
                ),
              ],
            ] else ...[
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _hostController,
                      decoration: const InputDecoration(
                        labelText: 'Host IP',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: TextField(
                      controller: _portController,
                      decoration: const InputDecoration(
                        labelText: 'Port',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _pinController,
                decoration: const InputDecoration(
                  labelText: '6-Digit PIN',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _fpController,
                decoration: const InputDecoration(
                  labelText: 'SHA-256 Fingerprint',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _submit,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              label: const Text('Pair Device'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows [StarkLanPairingCard] inside a modal bottom sheet and returns the
/// paired [PairedDevice] if pairing succeeds.
Future<PairedDevice?> showStarkLanPairingSheet(
  BuildContext context, {
  required PairingClient pairingClient,
  required String clientName,
  Future<String?> Function()? onScanQr,
}) {
  return showModalBottomSheet<PairedDevice>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(ctx).bottom + 16,
      ),
      child: StarkLanPairingCard(
        pairingClient: pairingClient,
        clientName: clientName,
        onScanQr: onScanQr,
        onPaired: (device) => Navigator.of(ctx).pop(device),
      ),
    ),
  );
}
