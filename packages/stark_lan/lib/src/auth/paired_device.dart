import 'package:meta/meta.dart';

/// Represents a paired local host device and its stored credentials.
@immutable
class PairedDevice {
  /// Creates a [PairedDevice].
  const PairedDevice({
    required this.deviceId,
    required this.name,
    required this.certificateFingerprint,
    required this.clientId,
    required this.accessToken,
    required this.refreshToken,
    required this.port,
    required this.pairedAt,
    this.lastKnownHost,
  });

  /// Restores a [PairedDevice] from a JSON map.
  factory PairedDevice.fromJson(Map<String, dynamic> json) {
    return PairedDevice(
      deviceId: json['deviceId'] as String,
      name: json['name'] as String,
      certificateFingerprint: json['certificateFingerprint'] as String,
      clientId: json['clientId'] as String,
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      port: json['port'] as int,
      pairedAt: DateTime.parse(json['pairedAt'] as String),
      lastKnownHost: json['lastKnownHost'] as String?,
    );
  }

  /// Unique identifier of the paired host device.
  final String deviceId;

  /// Human-readable display name of the host device.
  final String name;

  /// Normalized SHA-256 DER fingerprint of the host's TLS certificate.
  final String certificateFingerprint;

  /// Unique client identifier assigned to this app instance by the host.
  final String clientId;

  /// Bearer access token for authenticated requests.
  final String accessToken;

  /// Refresh token used to rotate [accessToken].
  final String refreshToken;

  /// Local TLS port on the host device.
  final int port;

  /// Timestamp when pairing completed.
  final DateTime pairedAt;

  /// Cached LAN host/IP hint; never trusted without certificate pinning.
  final String? lastKnownHost;

  /// Returns a copy of this [PairedDevice] with updated fields.
  PairedDevice copyWith({
    String? name,
    String? certificateFingerprint,
    String? accessToken,
    String? refreshToken,
    int? port,
    String? lastKnownHost,
  }) {
    return PairedDevice(
      deviceId: deviceId,
      name: name ?? this.name,
      certificateFingerprint:
          certificateFingerprint ?? this.certificateFingerprint,
      clientId: clientId,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      port: port ?? this.port,
      pairedAt: pairedAt,
      lastKnownHost: lastKnownHost ?? this.lastKnownHost,
    );
  }

  /// Serializes this [PairedDevice] to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'deviceId': deviceId,
        'name': name,
        'certificateFingerprint': certificateFingerprint,
        'clientId': clientId,
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'port': port,
        'pairedAt': pairedAt.toUtc().toIso8601String(),
        if (lastKnownHost != null) 'lastKnownHost': lastKnownHost,
      };
}
