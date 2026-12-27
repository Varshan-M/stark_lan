import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../exceptions/stark_lan_exceptions.dart';

/// Factory and helpers for strict SHA-256 certificate-pinned TLS clients.
///
/// Never globally disables SSL verification and never accepts certificates whose
/// DER SHA-256 fingerprint does not exactly match the expected pin.
class PinnedTlsHttpClient {
  const PinnedTlsHttpClient._();

  static final RegExp _hex64 = RegExp(r'^[0-9a-f]{64}$');

  /// Normalizes a SHA-256 hex fingerprint (stripping `:` and whitespace) and
  /// validates that it is exactly 64 hexadecimal characters.
  static String normalizeSha256Hex(String fingerprint) {
    final normalized =
        fingerprint.replaceAll(':', '').replaceAll(' ', '').toLowerCase();
    if (!_hex64.hasMatch(normalized)) {
      throw StarkLanPairingException(
        'Invalid SHA-256 certificate fingerprint format.',
      );
    }
    return normalized;
  }

  /// Computes the lowercase hex SHA-256 digest of [cert]'s DER-encoded bytes.
  static String computeCertificateSha256(X509Certificate cert) {
    return sha256.convert(cert.der).toString().toLowerCase();
  }

  /// Compares two strings in constant time to avoid timing side-channels.
  static bool constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Creates a `dart:io` [HttpClient] pinned to [expectedSha256Fingerprint].
  ///
  /// Only certificates whose DER SHA-256 digest matches
  /// [expectedSha256Fingerprint] are accepted.
  static HttpClient createIoHttpClient({
    required String expectedSha256Fingerprint,
    Duration connectionTimeout = const Duration(seconds: 5),
    void Function(String expected, String actual)? onPinMismatch,
  }) {
    final expected = normalizeSha256Hex(expectedSha256Fingerprint);
    final client = HttpClient()..connectionTimeout = connectionTimeout;

    client.badCertificateCallback = (
      X509Certificate cert,
      String host,
      int port,
    ) {
      final actual = computeCertificateSha256(cert);
      final matches = constantTimeEquals(actual, expected);
      if (!matches) {
        onPinMismatch?.call(expected, actual);
      }
      return matches;
    };

    return client;
  }

  /// Creates a `package:http` [http.Client] pinned to
  /// [expectedSha256Fingerprint].
  static http.Client createHttpClient({
    required String expectedSha256Fingerprint,
    Duration connectionTimeout = const Duration(seconds: 5),
    String? accessToken,
    String? clientId,
  }) {
    final ioClient = createIoHttpClient(
      expectedSha256Fingerprint: expectedSha256Fingerprint,
      connectionTimeout: connectionTimeout,
    );
    return _AuthenticatedPinnedClient(
      IOClient(ioClient),
      accessToken: accessToken,
      clientId: clientId,
    );
  }
}

class _AuthenticatedPinnedClient extends http.BaseClient {
  _AuthenticatedPinnedClient(
    this._inner, {
    this.accessToken,
    this.clientId,
  });

  final http.Client _inner;
  final String? accessToken;
  final String? clientId;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (accessToken != null && accessToken!.isNotEmpty) {
      request.headers.putIfAbsent('Authorization', () => 'Bearer $accessToken');
    }
    if (clientId != null && clientId!.isNotEmpty) {
      request.headers.putIfAbsent('X-StarkLAN-Client', () => clientId!);
    }
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
  }
}
