## 0.3.1

- Simplify pairing API to QR/URI pairing (removed `pairWithPin`).

## 0.3.0

- Add `FileCredentialStore` for persistent pure-Dart credential storage across restarts.
- Add `PairingClient.pairWithPin` for 6-digit PIN pairing on camera-less/desktop devices.
- Add `StarkLanClient.connectWebSocket` for authenticated, SHA-256 certificate-pinned `wss://` streaming.

## 0.2.1

- Add author attribution (`Varshan M`) to `README.md`.

## 0.2.0

- Add `MulticastLockHandler` and `NoopMulticastLockHandler` hooks to `MdnsLanDiscovery` so Android apps can acquire/release `WifiManager.MulticastLock` around mDNS discovery.
- Implement `WifiManager.MulticastLock` `MethodChannel` in the Flutter `example/` app and document Android multicast lock + `adb reverse` fallback for AP-isolated Wi-Fi.

## 0.1.3

- Add StarkLAN Arc Reactor logo banner to `README.md`.

## 0.1.2

- Replace ASCII architecture diagram in `README.md` with rendered diagram image.

## 0.1.1

- Format all library and test files with `dart format` for full pub.dev static analysis compliance.

## 0.1.0

- Initial release of `stark_lan`:
  - `PairingPayload` & `PairingClient` for ephemeral, single-use QR/PIN pairing over pinned TLS.
  - `PinnedTlsHttpClient` with strict constant-time SHA-256 DER fingerprint verification.
  - `MdnsLanDiscovery` (`_starklan._tcp.local`) and `StaticLanDiscovery` with IP-change re-resolution.
  - `StarkLanClient` (`http.BaseClient`) with `connectionState` stream, automatic token refresh, and safe opt-in `CloudFallbackPolicy`.
  - `CredentialStore` abstraction with `InMemoryCredentialStore`.
