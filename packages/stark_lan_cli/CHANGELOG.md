## 0.1.0-dev.1

- Initial release of `stark_lan_cli`:
  - Self-signed ECDSA P-256 certificate generator with SHA-256 DER fingerprint output.
  - Strict loopback-only HTTPS reverse proxy (`starklan expose`).
  - Short-lived single-use QR/PIN pairing, per-IP rate limiting, token rotation, and client revocation.
