# stark_lan

**Secure Local Network Connectivity SDK for Flutter with Optional Cloud Fallback.**

`stark_lan` enables Flutter apps on mobile (Android & iOS) to discover and securely communicate with any local HTTP service (FastAPI, Ollama, Express, Go, Raspberry Pi services, etc.) over the same Wi-Fi/LAN—with **zero manual `.crt` pasting** and **zero hardcoded LAN IPs**.

## Security Guarantees
- **Strict SHA-256 Certificate Pinning:** Uses constant-time DER SHA-256 verification. Never globally disables SSL verification.
- **Ephemeral One-Time Pairing:** QR/PIN codes are short-lived and single-use, exchanged over pinned TLS for per-device credentials.
- **Token Rotation & Revocation:** Automatic `401` token refresh and instant host-side client revocation.
- **Safe Optional Cloud Fallback:** Works 100% offline by default. Opt-in `CloudFallbackPolicy` guards sensitive path prefixes and prevents duplicate `POST` execution.

## Quick Start

```dart
import 'package:stark_lan/stark_lan.dart';

final store = InMemoryCredentialStore(); // Use OS-backed secure storage in prod
final discovery = MdnsLanDiscovery();
final pairing = PairingClient(credentialStore: store, discovery: discovery);

// 1. Pair once from QR/PIN URI
final device = await pairing.pairFromUri(
  scannedQrUri,
  clientName: 'My Phone',
);

// 2. Make authenticated, pinned HTTPS requests
final client = StarkLanClient(
  deviceId: device.deviceId,
  credentialStore: store,
  discovery: discovery,
  pairingClient: pairing,
);

final response = await client.get(Uri.parse('/health'));
```

## Platform Setup

### Android (`android/app/src/main/AndroidManifest.xml`)
```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />
```

### iOS (`ios/Runner/Info.plist`)
```xml
<key>NSLocalNetworkUsageDescription</key>
<string>Used to securely discover and connect to paired local services.</string>
<key>NSBonjourServices</key>
<array>
  <string>_starklan._tcp</string>
</array>
```
