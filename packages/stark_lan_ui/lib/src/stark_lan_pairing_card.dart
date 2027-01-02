import 'package:flutter/material.dart';
import 'package:stark_lan/stark_lan.dart';

/// Drop-in Material 3 pairing widget supporting QR code scanning (via
/// [onScanQr]) and `starklan://pair` URI pairing.
class StarkLanPairingCard extends StatefulWidget {
  /// Creates a [StarkLanPairingCard].
  const StarkLanPairingCard({
    super.key,
    required this.pairingClient,
    required this.clientName,
    this.onPaired,
    this.onScanQr,
  });

  /// [PairingClient] used to execute the handshake.
  final PairingClient pairingClient;

  /// Human-readable name identifying this client device to the host.
  final String clientName;

  /// Called when pairing succeeds with the resulting [PairedDevice].
  final ValueChanged<PairedDevice>? onPaired;

  /// Optional callback to launch a QR scanner and return the scanned URI.
  final Future<String?> Function()? onScanQr;

  @override
  State<StarkLanPairingCard> createState() => _StarkLanPairingCardState();
}

class _StarkLanPairingCardState extends State<StarkLanPairingCard> {
  final _uriController = TextEditingController();

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _uriController.dispose();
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
      final device = await widget.pairingClient.pairFromUri(
        _uriController.text.trim(),
        clientName: widget.clientName,
      );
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
            if (widget.onScanQr != null) ...[
              FilledButton.icon(
                onPressed: _busy ? null : _scanQr,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan QR Code'),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _uriController,
              decoration: const InputDecoration(
                labelText: 'starklan://pair URI',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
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
