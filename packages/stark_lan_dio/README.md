# stark_lan_dio

Optional [Dio](https://pub.dev/packages/dio) `HttpClientAdapter` for **StarkLAN (`stark_lan`)**.

Delegates all TLS pinning, mDNS discovery, token refresh, and safe cloud fallback directly to `StarkLanClient` with zero duplicated security logic.

## Usage

```dart
import 'package:dio/dio.dart';
import 'package:stark_lan/stark_lan.dart';
import 'package:stark_lan_dio/stark_lan_dio.dart';

final dio = Dio()..httpClientAdapter = StarkLanDioAdapter(starkLanClient);
final response = await dio.get('/api/ping');
```
