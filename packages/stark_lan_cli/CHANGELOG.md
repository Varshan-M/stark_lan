## 0.2.1

- Simplify pairing flow to QR/URI only (removed 6-digit PIN overhead while keeping rate limiting).

## 0.2.0

- Add live mDNS responder (`MdnsAdvertiser`) advertising `_starklan._tcp.local` on `224.0.0.251:5353`.
- Add authenticated `wss://` WebSocket upgrade proxying to `--target`.
- Return `deviceId` in `/__starklan/pair` response for `PairingClient.pairWithPin`.

## 0.1.3

- Compact half-block terminal QR code (`--no-qr` flag supported) and shorter pairing URI.
- Increase default pairing TTL to 300 seconds (`--ttl` configurable).

## 0.1.2

- Pin `qr: ^3.0.2` to match Dart 3.5+ compatibility and restore full static analysis & platform scores.

## 0.1.1

- Add `example/main.dart` and widen `qr` dependency constraint to `>=3.0.2 <5.0.0`.

## 0.1.0

- Initial release of `stark_lan_cli`:
  - Self-signed ECDSA P-256 certificate generator with SHA-256 DER fingerprint output.
  - Strict loopback-only HTTPS reverse proxy (`starklan expose`).
  - Short-lived single-use QR/PIN pairing, per-IP rate limiting, token rotation, and client revocation.
