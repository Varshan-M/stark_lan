import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_ui/stark_lan_ui.dart';

void main() {
  testWidgets('StarkLanStatusBadge updates reactively from stream',
      (WidgetTester tester) async {
    final controller = StreamController<StarkLanConnectionState>.broadcast();
    addTearDown(controller.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StarkLanStatusBadge(
            connectionStateStream: controller.stream,
          ),
        ),
      ),
    );

    expect(find.text('Disconnected'), findsOneWidget);

    controller.add(StarkLanConnectionState.connectedLocal);
    await tester.pumpAndSettle();
    expect(find.text('LAN Encrypted'), findsOneWidget);

    controller.add(StarkLanConnectionState.connectedCloud);
    await tester.pumpAndSettle();
    expect(find.text('Cloud Fallback'), findsOneWidget);
  });

  testWidgets('StarkLanPairingCard renders Scan QR Code and URI input',
      (WidgetTester tester) async {
    final pairingClient = PairingClient(
      credentialStore: InMemoryCredentialStore(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StarkLanPairingCard(
            pairingClient: pairingClient,
            clientName: 'Widget Test',
            onScanQr: () async => null,
          ),
        ),
      ),
    );

    expect(find.text('Scan QR Code'), findsOneWidget);
    expect(find.text('starklan://pair URI'), findsOneWidget);
    expect(find.text('Pair Device'), findsOneWidget);
  });
}
