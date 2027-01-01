![StarkLAN](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/logo.svg)

# stark_lan_dio

[![StarkLAN CI](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml/badge.svg)](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml)
[![pub package](https://img.shields.io/pub/v/stark_lan_dio.svg)](https://pub.dev/packages/stark_lan_dio)
[![pub points](https://img.shields.io/pub/points/stark_lan_dio)](https://pub.dev/packages/stark_lan_dio/score)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/Varshan-M/stark_lan/blob/main/LICENSE)

**Optional [Dio](https://pub.dev/packages/dio) `HttpClientAdapter` for [StarkLAN (`stark_lan`)](https://pub.dev/packages/stark_lan).**

`stark_lan_dio` lets apps already built with `Dio` use StarkLAN's strict SHA-256 TLS pinning, mDNS discovery, automatic token rotation, and safe optional cloud fallback—without rewriting your existing Dio API layer or duplicating security logic.

---

## Security Architecture

![StarkLAN Security & Pairing Architecture](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/architecture.jpg)

---

## Features

- **Zero Duplicated Security Logic:** Delegates all TLS pinning, mDNS discovery, `401` token refresh, and cloud fallback routing directly to `StarkLanClient`.
- **Drop-In `HttpClientAdapter`:** Assign `StarkLanDioAdapter(starkLanClient)` to `dio.httpClientAdapter` and keep using `dio.get`, `dio.post`, interceptors, and `CancelToken`.
- **Safe Retry Support:** Buffers request bodies cleanly into `http.Request` so token refresh and IP-change re-discovery retries work seamlessly.

---

## Installation

Add `stark_lan` and `stark_lan_dio` to your `pubspec.yaml`:

```yaml
dependencies:
  dio: ^5.4.0
  stark_lan: ^0.1.2
  stark_lan_dio: ^0.1.0
```

---

## Usage

```dart
import 'package:dio/dio.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_dio/stark_lan_dio.dart';

Future<void> main() async {
  final store = InMemoryCredentialStore(); // Use OS secure storage in prod
  final discovery = MdnsLanDiscovery();
  final pairingClient = PairingClient(
    credentialStore: store,
    discovery: discovery,
  );

  final device = await pairingClient.pairFromUri(
    scannedQrUri,
    clientName: 'Pixel 9',
  );

  final starkClient = StarkLanClient(
    deviceId: device.deviceId,
    credentialStore: store,
    discovery: discovery,
    pairingClient: pairingClient,
  );

  final dio = Dio()..httpClientAdapter = StarkLanDioAdapter(starkClient);

  final response = await dio.get<Map<String, dynamic>>('/api/ping');
  print(response.data);

  dio.close();
}
```

---

## Ecosystem

| Package | Purpose |
| :--- | :--- |
| [`stark_lan`](https://pub.dev/packages/stark_lan) | Core Flutter/Dart SDK (pairing, pinning, discovery, routing) |
| [`stark_lan_cli`](https://pub.dev/packages/stark_lan_cli) | Companion CLI & strict loopback-only HTTPS reverse proxy |
| [`stark_lan_dio`](https://pub.dev/packages/stark_lan_dio) | Thin `Dio` `HttpClientAdapter` delegating to `stark_lan` |

---

## Author

Built by **Varshan M** ([GitHub](https://github.com/Varshan-M) · [LinkedIn](https://www.linkedin.com/in/varshanm/)).

---

## License

MIT License — see [LICENSE](LICENSE).
