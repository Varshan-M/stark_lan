![StarkLAN](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/logo.svg)

# stark_lan

[![StarkLAN CI](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml/badge.svg)](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml)
[![pub package](https://img.shields.io/pub/v/stark_lan.svg)](https://pub.dev/packages/stark_lan)
[![pub points](https://img.shields.io/pub/points/stark_lan)](https://pub.dev/packages/stark_lan/score)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/Varshan-M/stark_lan/blob/main/LICENSE)

**Secure Local Network Connectivity SDK for Flutter with Optional Cloud Fallback.**

`stark_lan` enables Flutter apps on Android and iOS to discover and securely communicate with any local HTTP service (FastAPI, Ollama, Express, Go, Raspberry Pi services, local dashboards, POS hubs) over the same Wi-Fi/LAN—with **zero manual `.crt` pasting** and **zero hardcoded LAN IPs**.

---

## Why StarkLAN?

Connecting a mobile app to a local server usually forces developers into fragile or insecure workarounds:

| Common Workaround | Problem | How `stark_lan` Solves It |
| :--- | :--- | :--- |
| Hardcoding `192.168.x.x` | Breaks whenever DHCP reassigns IPs | **mDNS discovery** keyed by `deviceId` with automatic IP re-resolution |
| `badCertificateCallback => true` | Disables TLS globally (vulnerable to MITM) | **Strict constant-time SHA-256 DER pinning** per paired device |
| Long-lived token in QR code | Anyone who sees the QR has permanent access | **Short-lived, single-use pairing code** exchanged over pinned TLS |
| Plain HTTP on LAN | Blocked by Android/iOS cleartext rules & readable on Wi-Fi | **Pinned HTTPS** with per-device bearer tokens, rotation, and revocation |
| Blind cloud fallback | Leaks local-only data or duplicates `POST` mutations | **Opt-in `CloudFallbackPolicy`** with sensitive-path & `POST` guards |

---

## Features

- **Automatic LAN Discovery:** Resolves `_starklan._tcp.local` via mDNS (`MdnsLanDiscovery`) and recovers automatically when the host IP or Wi-Fi network changes (`notifyNetworkChanged()`).
- **Two-Step Ephemeral Pairing:** Scans/parses `starklan://pair?...` URIs containing a short-lived, single-use code (or 6-digit PIN) and exchanges it over pinned TLS for per-device `accessToken` + `refreshToken`.
- **Strict SHA-256 Pinning:** `PinnedTlsHttpClient` verifies the exact 64-character SHA-256 DER certificate fingerprint in constant time. Never disables SSL globally.
- **Token Lifecycle Management:** Automatic `401` token refresh (`PairingClient.refreshToken`) and instant host-side client revocation.
- **Connection Status Stream:** Broadcasts `StarkLanConnectionState` (`discovering`, `connectedLocal`, `connectedCloud`, `disconnected`, `reconnecting`).
- **Safe Optional Cloud Fallback:** Works 100% offline by default. When configured with `CloudFallbackPolicy`, only falls back when local is unavailable, blocks `sensitivePathPrefixes`, and prevents duplicate non-idempotent `POST` execution (`StarkLanRequestAmbiguousException`).
- **Testable by Design:** Uses an abstract `CredentialStore` (`InMemoryCredentialStore` for tests, OS-backed secure storage in production).

---

## Security Architecture

![StarkLAN Security & Pairing Architecture](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/architecture.jpg)

---

## Installation

Add `stark_lan` to your `pubspec.yaml`:

```yaml
dependencies:
  stark_lan: ^0.2.0
```

For Dio users, also add `stark_lan_dio`:

```yaml
dependencies:
  stark_lan_dio: ^0.1.0-dev.1
```

---

## Platform Setup

### Android (`android/app/src/main/AndroidManifest.xml`)

Add the required network and multicast permissions inside `<manifest>`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />
```

On many physical Android devices, the Wi-Fi chip filters incoming mDNS packets unless the app also holds a `WifiManager.MulticastLock` during discovery. Pass a `MulticastLockHandler` (backed by a small `MethodChannel` in `MainActivity.kt`—see `example/`) to `MdnsLanDiscovery`:

```dart
final discovery = MdnsLanDiscovery(
  multicastLock: myAndroidMulticastLockHandler,
);
```

> **Tip (AP-Isolated Office/Campus Wi-Fi):** If your Wi-Fi blocks device-to-device traffic during USB development, `adb reverse tcp:8000 tcp:8000` is a handy USB fallback to forward `localhost:8000` on your phone directly to your laptop.

### iOS (`ios/Runner/Info.plist`)

iOS 14+ requires Local Network Privacy declarations for mDNS discovery:

```xml
<key>NSLocalNetworkUsageDescription</key>
<string>StarkLAN uses your local network to securely discover and connect to paired services on your Wi-Fi.</string>
<key>NSBonjourServices</key>
<array>
  <string>_starklan._tcp</string>
</array>
```

---

## Usage

### 1. Expose Your Local Service (`stark_lan_cli`)

Run the companion CLI next to any local HTTP service on your laptop or Raspberry Pi:

```bash
dart run bin/starklan.dart expose --target http://127.0.0.1:8000 --name MyLaptop
```

It prints a `starklan://pair?...` URI, a 6-digit PIN, and an ASCII QR code.

### 2. Pair Once in Flutter

```dart
import 'package:stark_lan/stark_lan.dart';

final store = InMemoryCredentialStore(); // Replace with OS secure storage in production
final discovery = MdnsLanDiscovery();
final pairingClient = PairingClient(
  credentialStore: store,
  discovery: discovery,
);

final device = await pairingClient.pairFromUri(
  scannedQrUri,
  clientName: 'Pixel 9',
);
```

### 3. Make Authenticated Pinned Requests

`StarkLanClient` extends `http.BaseClient`, so it works with any `package:http` code:

```dart
final client = StarkLanClient(
  deviceId: device.deviceId,
  credentialStore: store,
  discovery: discovery,
  pairingClient: pairingClient,
);

client.connectionState.listen((state) {
  // discovering, connectedLocal, connectedCloud, disconnected, reconnecting
});

final response = await client.get(Uri.parse('/health'));
```

### 4. Optional Safe Cloud Fallback

By default, `StarkLanClient` operates **local-only** with zero internet required. You can opt into cloud fallback with explicit safety guards:

```dart
final client = StarkLanClient(
  deviceId: device.deviceId,
  credentialStore: store,
  discovery: discovery,
  cloudFallbackPolicy: CloudFallbackPolicy(
    cloudFallbackUri: Uri.parse('https://api.example.com'),
    allowByDefault: true,
    sensitivePathPrefixes: const ['/local-secrets', '/admin'],
  ),
);
```

- Routes matching `sensitivePathPrefixes` **never** leave the LAN.
- Non-idempotent `POST`/`PUT`/`DELETE` requests **never** silently retry on the cloud if a local socket drops mid-flight (throws `StarkLanRequestAmbiguousException`).

---

## Error Handling

All SDK errors extend the sealed `StarkLanException` hierarchy for exhaustive handling:

- `StarkLanPairingException` — Malformed, expired, or already-used pairing code
- `StarkLanPinMismatchException` — Server certificate SHA-256 mismatch
- `StarkLanRateLimitedException` — Host rate limit triggered (`retryAfter` included)
- `StarkLanUnauthorizedException` — Revoked client or invalid refresh token
- `StarkLanUnavailableException` — Local host unreachable and cloud fallback disallowed
- `StarkLanClientIsolationException` — Wi-Fi AP/Client Isolation blocking LAN traffic
- `StarkLanRequestAmbiguousException` — Non-idempotent request failed mid-flight

---

## Ecosystem

| Package | Purpose |
| :--- | :--- |
| [`stark_lan`](https://github.com/Varshan-M/stark_lan/tree/main/packages/stark_lan) | Core Flutter/Dart SDK (pairing, pinning, discovery, routing) |
| [`stark_lan_cli`](https://github.com/Varshan-M/stark_lan/tree/main/packages/stark_lan_cli) | Companion CLI & strict loopback-only HTTPS reverse proxy |
| [`stark_lan_dio`](https://github.com/Varshan-M/stark_lan/tree/main/packages/stark_lan_dio) | Thin `Dio` `HttpClientAdapter` delegating to `stark_lan` |

---

## Quality & Verification

- **`pana` Score:** `160 / 160` (Dart file conventions `30/30`, Documentation `20/20`, Platform support `20/20`, Static analysis `50/50`, Up-to-date dependencies `40/40`)
- **Static Analysis:** `dart analyze --fatal-infos` — 0 issues
- **Test Suite:** 20 unit & security tests (`stark_lan`), 4 real pinned-TLS proxy integration tests (`stark_lan_cli`), 1 Dio adapter test (`stark_lan_dio`)

---

## Author

Built by **Varshan M** ([GitHub](https://github.com/Varshan-M) · [LinkedIn](https://www.linkedin.com/in/varshanm/)).

---

## License

MIT License — see [LICENSE](LICENSE).
