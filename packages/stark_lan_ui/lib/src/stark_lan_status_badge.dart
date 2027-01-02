import 'package:flutter/material.dart';
import 'package:stark_lan/stark_lan.dart';

/// Reactive Material 3 badge displaying the current [StarkLanConnectionState].
class StarkLanStatusBadge extends StatelessWidget {
  /// Creates a [StarkLanStatusBadge].
  const StarkLanStatusBadge({
    super.key,
    required this.connectionStateStream,
    this.initialState = StarkLanConnectionState.disconnected,
  });

  /// Broadcast stream of connection state changes from [StarkLanClient].
  final Stream<StarkLanConnectionState> connectionStateStream;

  /// Initial state shown before the stream emits a new value.
  final StarkLanConnectionState initialState;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<StarkLanConnectionState>(
      stream: connectionStateStream,
      initialData: initialState,
      builder: (context, snapshot) {
        final state = snapshot.data ?? initialState;
        final (icon, label, color) = switch (state) {
          StarkLanConnectionState.connectedLocal => (
              Icons.lock,
              'LAN Encrypted',
              Colors.green,
            ),
          StarkLanConnectionState.connectedCloud => (
              Icons.cloud_done_outlined,
              'Cloud Fallback',
              Colors.blue,
            ),
          StarkLanConnectionState.discovering => (
              Icons.wifi_find,
              'Discovering...',
              Colors.orange,
            ),
          StarkLanConnectionState.reconnecting => (
              Icons.sync,
              'Reconnecting...',
              Colors.orange,
            ),
          StarkLanConnectionState.disconnected => (
              Icons.wifi_off,
              'Disconnected',
              Colors.grey,
            ),
        };

        return Chip(
          avatar: Icon(icon, size: 18, color: color),
          label: Text(label),
        );
      },
    );
  }
}
