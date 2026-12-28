import 'package:meta/meta.dart';

import '../exceptions/stark_lan_exceptions.dart';
import '../security/pinned_tls_http_client.dart';

/// Parsed pairing payload from a `starklan://pair` QR code or manual URI.
///
/// Contains only a short-lived, one-time [oneTimeCode]—never a long-lived
/// bearer token.
@immutable
class PairingPayload {
  /// Creates a validated [PairingPayload].
  PairingPayload({
    required this.deviceId,
    required String certificateFingerprint,
    required this.oneTimeCode,
    required this.port,
    this.version = currentVersion,
    this.deviceName,
    this.hostHint,
  }) : certificateFingerprint =
            PinnedTlsHttpClient.normalizeSha256Hex(certificateFingerprint) {
    if (version != currentVersion) {
      throw StarkLanPairingException(
        'Unsupported pairing payload version: $version.',
      );
    }
    if (deviceId.trim().isEmpty) {
      throw const StarkLanPairingException('deviceId must not be empty.');
    }
    if (oneTimeCode.trim().isEmpty) {
      throw const StarkLanPairingException('oneTimeCode must not be empty.');
    }
    if (port < 1 || port > 65535) {
      throw StarkLanPairingException('Invalid port: $port.');
    }
  }

  /// Parses a `starklan://pair?...` URI string into a [PairingPayload].
  factory PairingPayload.parse(String rawUri) {
    final Uri uri;
    try {
      uri = Uri.parse(rawUri.trim());
    } on FormatException catch (e) {
      throw StarkLanPairingException('Malformed pairing URI.', e);
    }

    if (uri.scheme != scheme || uri.host != host) {
      throw StarkLanPairingException(
        'Invalid pairing URI scheme or host: ${uri.scheme}://${uri.host}.',
      );
    }

    final params = uri.queryParameters;
    final versionRaw = params['v'] ?? '1';
    final version = int.tryParse(versionRaw);
    if (version == null) {
      throw StarkLanPairingException('Invalid version parameter: $versionRaw.');
    }

    final deviceId = params['id'];
    final fingerprint = params['fp'];
    final code = params['code'];
    final portRaw = params['port'];

    if (deviceId == null ||
        fingerprint == null ||
        code == null ||
        portRaw == null) {
      throw const StarkLanPairingException(
        'Pairing URI is missing required parameters (id, fp, code, port).',
      );
    }

    final port = int.tryParse(portRaw);
    if (port == null) {
      throw StarkLanPairingException('Invalid port parameter: $portRaw.');
    }

    return PairingPayload(
      version: version,
      deviceId: deviceId,
      certificateFingerprint: fingerprint,
      oneTimeCode: code,
      port: port,
      deviceName: params['name'],
      hostHint: params['host'],
    );
  }

  /// URI scheme for StarkLAN pairing payloads.
  static const String scheme = 'starklan';

  /// URI host for StarkLAN pairing payloads.
  static const String host = 'pair';

  /// Current supported pairing payload version.
  static const int currentVersion = 1;

  /// Protocol version of this payload.
  final int version;

  /// Stable unique identifier of the host device.
  final String deviceId;

  /// Normalized lowercase 64-character SHA-256 DER certificate fingerprint.
  final String certificateFingerprint;

  /// Short-lived, single-use pairing code exchanged over pinned TLS.
  final String oneTimeCode;

  /// Local TLS port on the host device.
  final int port;

  /// Optional human-readable host name.
  final String? deviceName;

  /// Optional LAN IP/hostname hint (always verified against mDNS & cert pin).
  final String? hostHint;

  /// Serializes this payload back into a `starklan://pair?...` URI.
  Uri toUri() {
    final query = <String, String>{
      'v': version.toString(),
      'id': deviceId,
      'fp': certificateFingerprint,
      'code': oneTimeCode,
      'port': port.toString(),
      if (deviceName != null && deviceName!.isNotEmpty) 'name': deviceName!,
      if (hostHint != null && hostHint!.isNotEmpty) 'host': hostHint!,
    };
    return Uri(scheme: scheme, host: host, queryParameters: query);
  }
}
