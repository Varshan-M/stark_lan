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

  testWidgets('StarkLanPairingCard toggles between QR/URI and 6-Digit PIN',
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
            showPinTab: true,
          ),
        ),
      ),
    );

    expect(find.text('starklan://pair URI'), findsOneWidget);

    await tester.tap(find.text('6-Digit PIN'));
    await tester.pumpAndSettle();

    expect(find.text('Host IP'), findsOneWidget);
    expect(find.text('SHA-256 Fingerprint'), findsOneWidget);
  });
}
