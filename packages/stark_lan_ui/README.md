![StarkLAN](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/logo.png)

# stark_lan_ui

[![StarkLAN CI](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml/badge.svg)](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml)
[![pub package](https://img.shields.io/pub/v/stark_lan_ui.svg)](https://pub.dev/packages/stark_lan_ui)
[![pub points](https://img.shields.io/pub/points/stark_lan_ui)](https://pub.dev/packages/stark_lan_ui/score)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/Varshan-M/stark_lan/blob/main/LICENSE)

**Drop-in Flutter Material 3 UI widgets for [StarkLAN (`stark_lan`)](https://pub.dev/packages/stark_lan).**

`stark_lan_ui` gives your Flutter app ready-made pairing and connection-status UI without forcing heavy camera or UI dependencies into the core `stark_lan` SDK.

---

## Security Architecture

![StarkLAN Security & Pairing Architecture](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/architecture.jpg)

---

## Features

- **`StarkLanStatusBadge`:** Reactive Material 3 `Chip` listening to `StarkLanClient.connectionState` with distinct icons and labels for `LAN Encrypted`, `Cloud Fallback`, `Discovering...`, `Reconnecting...`, and `Disconnected`.
- **`StarkLanPairingCard`:** Clean Material 3 pairing card with a built-in segmented toggle between **QR / `starklan://pair` URI** and **6-Digit PIN + SHA-256 Fingerprint** modes.
- **`showStarkLanPairingSheet`:** One-line modal bottom sheet wrapper returning `Future<PairedDevice?>`.
- **Scanner-Agnostic:** Accepts an optional `onScanQr` callback so you can plug in any QR scanner package (such as `mobile_scanner`) without adding camera dependencies you don't need.

---

## Installation

Add `stark_lan` and `stark_lan_ui` to your `pubspec.yaml`:

```yaml
dependencies:
  stark_lan: ^0.3.0
  stark_lan_ui: ^0.1.1
```

---

## Usage

### 1. Reactive Connection Status Badge

```dart
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_ui/stark_lan_ui.dart';

StarkLanStatusBadge(
  connectionStateStream: client.connectionState,
  initialState: client.currentState,
)
```

### 2. Modal Pairing Sheet (QR / URI + 6-Digit PIN)

```dart
final device = await showStarkLanPairingSheet(
  context,
  pairingClient: pairingClient,
  clientName: 'My Flutter App',
  onScanQr: () async {
    // Optional: open your QR scanner and return the scanned starklan://pair URI
    return await openMyQrScanner(context);
  },
);

if (device != null) {
  final client = StarkLanClient(
    deviceId: device.deviceId,
    credentialStore: store,
    discovery: discovery,
    pairingClient: pairingClient,
  );
}
```

### 3. Embedded Pairing Card

```dart
StarkLanPairingCard(
  pairingClient: pairingClient,
  clientName: 'Desktop Dashboard',
  onPaired: (device) {
    // Save active device and connect StarkLanClient
  },
)
```

---

## Ecosystem

| Package | Purpose |
| :--- | :--- |
| [`stark_lan`](https://pub.dev/packages/stark_lan) | Core Flutter/Dart SDK (pairing, pinning, discovery, routing, WebSocket) |
| [`stark_lan_cli`](https://pub.dev/packages/stark_lan_cli) | Companion CLI & strict loopback-only HTTPS/WSS reverse proxy + mDNS |
| [`stark_lan_dio`](https://pub.dev/packages/stark_lan_dio) | Thin `Dio` `HttpClientAdapter` delegating to `stark_lan` |
| [`stark_lan_ui`](https://pub.dev/packages/stark_lan_ui) | Optional Material 3 pairing sheet & status badge widgets |

---

## Author

Built by **Varshan M** ([GitHub](https://github.com/Varshan-M) · [LinkedIn](https://www.linkedin.com/in/varshanm/)).

---

## License

MIT License — see [LICENSE](LICENSE).
