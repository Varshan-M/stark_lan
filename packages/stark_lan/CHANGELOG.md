## 0.1.0-dev.1

- Initial release of `stark_lan`:
  - `PairingPayload` & `PairingClient` for ephemeral, single-use QR/PIN pairing over pinned TLS.
  - `PinnedTlsHttpClient` with strict constant-time SHA-256 DER fingerprint verification.
  - `MdnsLanDiscovery` (`_starklan._tcp.local`) and `StaticLanDiscovery` with IP-change re-resolution.
  - `StarkLanClient` (`http.BaseClient`) with `connectionState` stream, automatic token refresh, and safe opt-in `CloudFallbackPolicy`.
  - `CredentialStore` abstraction with `InMemoryCredentialStore`.
