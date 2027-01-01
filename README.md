![StarkLAN](doc/logo.svg)

# StarkLAN (`stark_lan`)

[![StarkLAN CI](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml/badge.svg)](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml)
[![pub package](https://img.shields.io/pub/v/stark_lan.svg)](https://pub.dev/packages/stark_lan)
[![pub points](https://img.shields.io/pub/points/stark_lan)](https://pub.dev/packages/stark_lan/score)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**Secure Local Network Connectivity SDK for Flutter with Optional Cloud Fallback.**

StarkLAN lets Flutter apps on Android and iOS discover and securely communicate with any local HTTP service (FastAPI, Ollama, Express, Go, Raspberry Pi services, etc.) over the same Wi-Fi/LAN—using strict SHA-256 certificate pinning, ephemeral one-time QR/PIN pairing, and automatic IP-change recovery.

![StarkLAN Security & Pairing Architecture](doc/architecture.jpg)

## Packages

- [`packages/stark_lan`](packages/stark_lan) — Core SDK (ephemeral pairing, constant-time SHA-256 TLS pinning, mDNS discovery, `CredentialStore`, `StarkLanClient`, safe optional cloud fallback)
- [`packages/stark_lan_cli`](packages/stark_lan_cli) — Companion CLI & strict loopback-only HTTPS reverse proxy with ECDSA P-256 cert generation, QR/PIN pairing, rate limiting, and client revocation
- [`packages/stark_lan_dio`](packages/stark_lan_dio) — Optional thin `Dio` `HttpClientAdapter`
- [`example/`](example) — Complete Flutter demo app with Android & iOS permissions

## Quick Start

1. **Expose any local service on your laptop/host:**
   ```bash
   cd packages/stark_lan_cli
   dart run bin/starklan.dart expose --target http://127.0.0.1:8000
   ```
2. **Run the Flutter example app on a phone on the same Wi-Fi:**
   ```bash
   cd example
   flutter run
   ```
3. Paste the `starklan://pair?...` URI from the CLI into the app, tap **Pair Device**, and send pinned HTTPS requests!

## Author

Built by **Varshan M** ([GitHub](https://github.com/Varshan-M) · [LinkedIn](https://www.linkedin.com/in/varshanm/)).

## License

MIT License — see [LICENSE](LICENSE).
