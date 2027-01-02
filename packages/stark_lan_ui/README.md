![StarkLAN](https://raw.githubusercontent.com/Varshan-M/stark_lan/main/doc/logo.png)

# stark_lan_ui

[![StarkLAN CI](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml/badge.svg)](https://github.com/Varshan-M/stark_lan/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/Varshan-M/stark_lan/blob/main/LICENSE)

Optional Flutter Material 3 widgets for **[StarkLAN (`stark_lan`)](https://pub.dev/packages/stark_lan)**:
- **`StarkLanStatusBadge`** — Reactive connection status pill (`discovering`, `connectedLocal`, `connectedCloud`, `disconnected`, `reconnecting`)
- **`StarkLanPairingCard`** & **`showStarkLanPairingSheet`** — Drop-in pairing UI supporting `starklan://pair` URIs, custom QR scanner callbacks, and 6-digit PIN pairing.

## Usage

```dart
import 'package:stark_lan_ui/stark_lan_ui.dart';

StarkLanStatusBadge(
  connectionStateStream: client.connectionState,
  initialState: client.currentState,
);
```

## Author

Built by **Varshan M** ([GitHub](https://github.com/Varshan-M) · [LinkedIn](https://www.linkedin.com/in/varshanm/)).

## License

MIT License — see [LICENSE](LICENSE).
