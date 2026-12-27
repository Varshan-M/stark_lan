# stark_lan_cli

Companion CLI and strict HTTPS reverse proxy for **StarkLAN (`stark_lan`)**.

Wraps any local HTTP service (e.g. `http://127.0.0.1:8000`) in a self-signed ECDSA P-256 TLS reverse proxy with ephemeral QR/PIN pairing, per-IP rate limiting, token rotation, and loopback-only target isolation.

## Usage

```bash
dart run bin/starklan.dart expose --target http://127.0.0.1:8000 --port 8443 --name MyLaptop
```

### Options
- `--target` (`-t`): Loopback HTTP service to expose (default: `http://127.0.0.1:8000`).
- `--port` (`-p`): TLS port to listen on (default: `8443`).
- `--name` (`-n`): Human-readable device name shown during pairing.
- `--host`: Optional LAN IPv4 override for the pairing URI.
