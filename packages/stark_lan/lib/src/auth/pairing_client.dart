import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../discovery/lan_discovery.dart';
import '../exceptions/stark_lan_exceptions.dart';
import '../security/pinned_tls_http_client.dart';
import 'credential_store.dart';
import 'paired_device.dart';
import 'pairing_payload.dart';

/// Signature for creating a pinned [http.Client] for a given SHA-256
/// fingerprint.
typedef PinnedClientFactory = http.Client Function(
  String fingerprint, {
  void Function(String expected, String actual)? onPinMismatch,
});

/// Handles the two-step ephemeral QR/PIN pairing handshake and token rotation
/// over strict SHA-256 pinned TLS.
class PairingClient {
  /// Creates a [PairingClient].
  PairingClient({
    required CredentialStore credentialStore,
    LanDiscovery? discovery,
    PinnedClientFactory? clientFactory,
    this.requestTimeout = const Duration(seconds: 8),
  })  : _credentialStore = credentialStore,
        _discovery = discovery,
        _clientFactory = clientFactory ?? _defaultClientFactory;

  final CredentialStore _credentialStore;
  final LanDiscovery? _discovery;
  final PinnedClientFactory _clientFactory;

  /// Timeout applied to pairing and token-refresh HTTP calls.
  final Duration requestTimeout;

  static http.Client _defaultClientFactory(
    String fingerprint, {
    void Function(String expected, String actual)? onPinMismatch,
  }) {
    final ioClient = PinnedTlsHttpClient.createIoHttpClient(
      expectedSha256Fingerprint: fingerprint,
      onPinMismatch: onPinMismatch,
    );
    return IOClient(ioClient);
  }

  /// Parses [rawUri] and executes [pair].
  Future<PairedDevice> pairFromUri(
    String rawUri, {
    required String clientName,
    String? overrideHost,
  }) {
    final payload = PairingPayload.parse(rawUri);
    return pair(payload, clientName: clientName, overrideHost: overrideHost);
  }

  /// Pairs with a host using a 6-digit [pin], [host], [port], and
  /// [expectedFingerprint] (ideal for desktop, TV, or camera-less devices).
  Future<PairedDevice> pairWithPin({
    required String host,
    required int port,
    required String pin,
    required String expectedFingerprint,
    required String clientName,
    String? deviceId,
  }) {
    final resolvedId = (deviceId != null && deviceId.trim().isNotEmpty)
        ? deviceId
        : '$host:$port';
    final payload = PairingPayload(
      deviceId: resolvedId,
      certificateFingerprint: expectedFingerprint,
      oneTimeCode: pin.trim(),
      port: port,
      hostHint: host,
    );
    return pair(payload, clientName: clientName, overrideHost: host);
  }

  /// Exchanges a short-lived [PairingPayload] for per-device credentials over
  /// pinned TLS and saves the resulting [PairedDevice] in [CredentialStore].
  Future<PairedDevice> pair(
    PairingPayload payload, {
    required String clientName,
    String? overrideHost,
  }) async {
    final host = await _resolveHost(payload, overrideHost: overrideHost);
    final endpoint = Uri.https('$host:${payload.port}', '/__starklan/pair');

    String? mismatchedExpected;
    String? mismatchedActual;

    final client = _clientFactory(
      payload.certificateFingerprint,
      onPinMismatch: (expected, actual) {
        mismatchedExpected = expected;
        mismatchedActual = actual;
      },
    );

    try {
      final response = await client
          .post(
            endpoint,
            headers: const <String, String>{
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'pairingCode': payload.oneTimeCode,
              'clientName': clientName,
            }),
          )
          .timeout(requestTimeout);

      if (response.statusCode == 429) {
        final retrySeconds =
            int.tryParse(response.headers['retry-after'] ?? '');
        throw StarkLanRateLimitedException(
          'Too many pairing attempts.',
          retryAfter:
              retrySeconds != null ? Duration(seconds: retrySeconds) : null,
        );
      }

      if (response.statusCode == 401 ||
          response.statusCode == 403 ||
          response.statusCode == 410) {
        throw StarkLanPairingException(
          'Pairing rejected (${response.statusCode}): invalid or expired code.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StarkLanPairingException(
          'Unexpected pairing status ${response.statusCode}.',
        );
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final clientId = json['clientId'] as String?;
      final accessToken = json['accessToken'] as String?;
      final refreshToken = json['refreshToken'] as String?;

      if (clientId == null || accessToken == null || refreshToken == null) {
        throw const StarkLanPairingException(
          'Pairing response missing required credential fields.',
        );
      }

      final resolvedDeviceId =
          (json['deviceId'] as String?) ?? payload.deviceId;
      final device = PairedDevice(
        deviceId: resolvedDeviceId,
        name: (json['deviceName'] as String?) ??
            payload.deviceName ??
            resolvedDeviceId,
        certificateFingerprint: payload.certificateFingerprint,
        clientId: clientId,
        accessToken: accessToken,
        refreshToken: refreshToken,
        port: payload.port,
        pairedAt: DateTime.now().toUtc(),
        lastKnownHost: host,
      );

      await _credentialStore.saveDevice(device);
      return device;
    } on HandshakeException catch (e) {
      if (mismatchedExpected != null) {
        throw StarkLanPinMismatchException(
          'Server certificate SHA-256 fingerprint does not match pairing QR.',
          expectedFingerprint: mismatchedExpected!,
          actualFingerprint: mismatchedActual,
          cause: e,
        );
      }
      throw StarkLanPairingException('TLS handshake failed during pairing.', e);
    } on SocketException catch (e) {
      throw StarkLanUnavailableException(
        'Could not reach host $host:${payload.port} on the local network.',
        e,
      );
    } finally {
      client.close();
    }
  }

  /// Rotates the access/refresh tokens for [device] over pinned TLS.
  Future<PairedDevice> refreshToken(
    PairedDevice device, {
    required String host,
  }) async {
    final endpoint =
        Uri.https('$host:${device.port}', '/__starklan/token/refresh');

    String? mismatchedExpected;
    String? mismatchedActual;

    final client = _clientFactory(
      device.certificateFingerprint,
      onPinMismatch: (expected, actual) {
        mismatchedExpected = expected;
        mismatchedActual = actual;
      },
    );

    try {
      final response = await client
          .post(
            endpoint,
            headers: const <String, String>{
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'clientId': device.clientId,
              'refreshToken': device.refreshToken,
            }),
          )
          .timeout(requestTimeout);

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const StarkLanUnauthorizedException(
          'Refresh token is invalid or this device has been revoked.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StarkLanUnauthorizedException(
          'Token refresh failed with status ${response.statusCode}.',
        );
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final newAccess = json['accessToken'] as String?;
      final newRefresh = json['refreshToken'] as String?;

      if (newAccess == null || newRefresh == null) {
        throw const StarkLanUnauthorizedException(
          'Token refresh response missing required fields.',
        );
      }

      final updated = device.copyWith(
        accessToken: newAccess,
        refreshToken: newRefresh,
        lastKnownHost: host,
      );
      await _credentialStore.saveDevice(updated);
      return updated;
    } on HandshakeException catch (e) {
      if (mismatchedExpected != null) {
        throw StarkLanPinMismatchException(
          'Server certificate SHA-256 fingerprint mismatch during refresh.',
          expectedFingerprint: mismatchedExpected!,
          actualFingerprint: mismatchedActual,
          cause: e,
        );
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<String> _resolveHost(
    PairingPayload payload, {
    String? overrideHost,
  }) async {
    if (overrideHost != null && overrideHost.isNotEmpty) {
      return overrideHost;
    }
    if (payload.hostHint != null && payload.hostHint!.isNotEmpty) {
      return payload.hostHint!;
    }
    if (_discovery != null) {
      final discovered = await _discovery.discoverDevice(payload.deviceId);
      if (discovered != null) {
        return discovered.host;
      }
    }
    throw StarkLanUnavailableException(
      'Unable to resolve local host for device ${payload.deviceId}.',
    );
  }
}
