![StarkLAN](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/logo.svg)

# stark_lan_cli

[![StarkLAN CI](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml/badge.svg)](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml)
[![pub package](https://img.shields.io/pub/v/stark_lan_cli.svg)](https://pub.dev/packages/stark_lan_cli)
[![pub points](https://img.shields.io/pub/points/stark_lan_cli)](https://pub.dev/packages/stark_lan_cli/score)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/Varshan-M/stark_lan/blob/main/LICENSE)

**Companion CLI and strict loopback-only HTTPS reverse proxy for [StarkLAN (`stark_lan`)](https://pub.dev/packages/stark_lan).**

`stark_lan_cli` wraps any local HTTP service (FastAPI, Ollama, Express, Go, Raspberry Pi services, etc.) in a self-signed ECDSA P-256 TLS reverse proxy with ephemeral QR/PIN pairing, per-IP rate limiting, token rotation, and instant device revocation—so your mobile Flutter app can connect over Wi-Fi without manual `.crt` pasting or hardcoded LAN IPs.

---

## Security Architecture

![StarkLAN Security & Pairing Architecture](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/architecture.jpg)

---

## Features

- **Ephemeral ECDSA P-256 TLS:** Generates a self-signed P-256 certificate with LAN IP Subject Alternative Names (SANs) and computes its exact SHA-256 DER fingerprint.
- **One-Time QR / 6-Digit PIN Pairing:** Issues short-lived (120s), single-use pairing credentials—never long-lived bearer tokens in QR codes.
- **PIN Brute-Force Rate Limiting:** Locks out clients after 5 failed pairing attempts within 5 minutes (`429 Too Many Requests` with `Retry-After`).
- **Loopback-Only Target Isolation:** Refuses non-loopback `--target` URLs by default and strips `Host`, `Authorization`, and `X-StarkLAN-Client` headers before forwarding to your local app.
- **Token Rotation & Device Revocation:** Supports `/__starklan/token/refresh` and per-client revocation.
- **Smart Wi-Fi IP Detection:** Automatically skips virtual adapters (`vEthernet`, `VirtualBox`, `VMware`, `WSL`, `Docker`) to pick your real Wi-Fi/LAN IP.

---

## Installation

Activate globally from pub.dev:

```bash
dart pub global activate stark_lan_cli
```

Or run directly from source inside `packages/stark_lan_cli`:

```bash
dart run bin/starklan.dart expose --target http://127.0.0.1:8000
```

---

## Usage

### Expose Any Local Service

```bash
starklan expose --target http://127.0.0.1:8000 --port 8443 --name MyLaptop
```

The CLI prints:
- Your LAN HTTPS address and SHA-256 certificate fingerprint
- A `starklan://pair?...` URI
- A 6-digit pairing PIN (with 120s expiry)
- An ASCII QR code right in your terminal

### CLI Options

| Flag | Short | Default | Description |
| :--- | :--- | :--- | :--- |
| `--target` | `-t` | `http://127.0.0.1:8000` | Loopback HTTP service URL to expose |
| `--port` | `-p` | `8443` | TLS port to bind on the LAN |
| `--name` | `-n` | System hostname | Human-readable host name shown in the app |
| `--host` | — | Auto-detected Wi-Fi IPv4 | Explicit LAN IPv4 override for the pairing URI |

---

## Control Endpoints

- `POST /__starklan/pair` — Exchanges a one-time QR code or 6-digit PIN for `{ clientId, accessToken, refreshToken }`.
- `POST /__starklan/token/refresh` — Rotates `{ accessToken, refreshToken }` for an active, non-revoked client.
- All other `/__starklan/*` paths return `404` and are never forwarded to `--target`.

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
