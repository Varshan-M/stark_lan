import 'dart:math';

/// Record of a paired client device managed by `stark_lan_cli`.
class PairedClientRecord {
  /// Creates a [PairedClientRecord].
  PairedClientRecord({
    required this.clientId,
    required this.clientName,
    required this.accessToken,
    required this.refreshToken,
    required this.pairedAt,
    this.revoked = false,
  });

  /// Unique client ID assigned during pairing.
  final String clientId;

  /// Human-readable name reported by the client.
  final String clientName;

  /// Current active bearer access token.
  String accessToken;

  /// Current active refresh token.
  String refreshToken;

  /// Timestamp when pairing completed.
  final DateTime pairedAt;

  /// Whether this client has been revoked.
  bool revoked;
}

/// Outcome of a pairing attempt.
sealed class PairingAttemptResult {
  const PairingAttemptResult();
}

/// Pairing succeeded and issued [client].
final class PairingSuccess extends PairingAttemptResult {
  /// Creates a [PairingSuccess].
  const PairingSuccess(this.client);

  /// The newly paired client record.
  final PairedClientRecord client;
}

/// Pairing failed due to invalid, expired, or already-used code.
final class PairingRejected extends PairingAttemptResult {
  /// Creates a [PairingRejected].
  const PairingRejected(this.reason, {this.statusCode = 410});

  /// Reason for rejection.
  final String reason;

  /// HTTP status code to return.
  final int statusCode;
}

/// Pairing blocked by PIN/code rate limiting.
final class PairingRateLimited extends PairingAttemptResult {
  /// Creates a [PairingRateLimited].
  const PairingRateLimited(this.retryAfterSeconds);

  /// Seconds to wait before retrying.
  final int retryAfterSeconds;
}

/// Manages single-use short-lived pairing codes, rate limiting, token issuance,
/// rotation, and device revocation.
class PairingRegistry {
  /// Creates a [PairingRegistry].
  PairingRegistry({
    this.pairingTtl = const Duration(seconds: 120),
    this.maxFailedAttempts = 5,
    this.rateLimitWindow = const Duration(minutes: 5),
    Random? random,
  }) : _random = random ?? Random.secure();

  /// Validity duration for each generated pairing code / PIN.
  final Duration pairingTtl;

  /// Maximum failed pairing attempts allowed within [rateLimitWindow].
  final int maxFailedAttempts;

  /// Sliding window for PIN/pairing rate limiting.
  final Duration rateLimitWindow;

  final Random _random;
  final Map<String, PairedClientRecord> _clients =
      <String, PairedClientRecord>{};
  final Map<String, List<DateTime>> _failedAttemptsByIp =
      <String, List<DateTime>>{};

  String? _activeQrCode;
  String? _activePin;
  DateTime? _pairingExpiresAt;
  bool _pairingConsumed = false;

  /// Generates a fresh single-use QR pairing code and 6-digit PIN.
  ({String qrCode, String pin, DateTime expiresAt}) createPairingSession() {
    _activeQrCode = _randomHex(16);
    _activePin = _randomPin();
    _pairingExpiresAt = DateTime.now().toUtc().add(pairingTtl);
    _pairingConsumed = false;
    return (
      qrCode: _activeQrCode!,
      pin: _activePin!,
      expiresAt: _pairingExpiresAt!,
    );
  }

  /// Attempts to consume [code] (either the QR code or 6-digit PIN) for
  /// [remoteIp].
  PairingAttemptResult attemptPairing({
    required String code,
    required String clientName,
    required String remoteIp,
  }) {
    final now = DateTime.now().toUtc();
    final retryAfter = _checkRateLimit(remoteIp, now);
    if (retryAfter != null) {
      return PairingRateLimited(retryAfter);
    }

    if (_activeQrCode == null || _pairingExpiresAt == null) {
      _recordFailure(remoteIp, now);
      return const PairingRejected('No active pairing session.',
          statusCode: 410);
    }

    if (_pairingConsumed) {
      _recordFailure(remoteIp, now);
      return const PairingRejected(
        'Pairing code has already been used.',
        statusCode: 410,
      );
    }

    if (now.isAfter(_pairingExpiresAt!)) {
      _recordFailure(remoteIp, now);
      return const PairingRejected('Pairing code has expired.',
          statusCode: 410);
    }

    final matches = _constantTimeEquals(code, _activeQrCode!) ||
        _constantTimeEquals(code, _activePin!);

    if (!matches) {
      _recordFailure(remoteIp, now);
      return const PairingRejected('Invalid pairing code.', statusCode: 401);
    }

    // Consume immediately so the code is strictly one-time.
    _pairingConsumed = true;
    _failedAttemptsByIp.remove(remoteIp);

    final client = PairedClientRecord(
      clientId: 'cli_${_randomHex(8)}',
      clientName: clientName.isEmpty ? 'Unknown Device' : clientName,
      accessToken: 'stk_acc_${_randomHex(24)}',
      refreshToken: 'stk_ref_${_randomHex(24)}',
      pairedAt: now,
    );
    _clients[client.clientId] = client;
    return PairingSuccess(client);
  }

  /// Validates an incoming request's bearer token and client ID.
  PairedClientRecord? authenticate({
    required String? authorizationHeader,
    required String? clientIdHeader,
  }) {
    if (authorizationHeader == null ||
        !authorizationHeader.startsWith('Bearer ')) {
      return null;
    }
    final token = authorizationHeader.substring(7).trim();
    if (token.isEmpty) return null;

    for (final client in _clients.values) {
      if (client.revoked) continue;
      if (clientIdHeader != null && clientIdHeader != client.clientId) {
        continue;
      }
      if (_constantTimeEquals(token, client.accessToken)) {
        return client;
      }
    }
    return null;
  }

  /// Rotates tokens for [clientId] if [refreshToken] matches and the client
  /// is not revoked.
  PairedClientRecord? rotateTokens({
    required String clientId,
    required String refreshToken,
  }) {
    final client = _clients[clientId];
    if (client == null || client.revoked) return null;
    if (!_constantTimeEquals(refreshToken, client.refreshToken)) return null;

    client.accessToken = 'stk_acc_${_randomHex(24)}';
    client.refreshToken = 'stk_ref_${_randomHex(24)}';
    return client;
  }

  /// Revokes access for [clientId].
  bool revokeClient(String clientId) {
    final client = _clients[clientId];
    if (client == null) return false;
    client.revoked = true;
    return true;
  }

  /// Returns an unmodifiable snapshot of all paired clients.
  List<PairedClientRecord> listClients() =>
      List<PairedClientRecord>.unmodifiable(_clients.values);

  int? _checkRateLimit(String remoteIp, DateTime now) {
    final attempts = _failedAttemptsByIp[remoteIp];
    if (attempts == null) return null;

    attempts.removeWhere((t) => now.difference(t) > rateLimitWindow);
    if (attempts.length < maxFailedAttempts) return null;

    final oldest = attempts.first;
    final elapsed = now.difference(oldest);
    final remaining = rateLimitWindow - elapsed;
    return remaining.inSeconds.clamp(1, rateLimitWindow.inSeconds);
  }

  void _recordFailure(String remoteIp, DateTime now) {
    final list = _failedAttemptsByIp.putIfAbsent(remoteIp, () => <DateTime>[]);
    list.add(now);
  }

  String _randomHex(int byteCount) {
    final buffer = StringBuffer();
    for (var i = 0; i < byteCount; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  String _randomPin() {
    final value = _random.nextInt(1000000);
    return value.toString().padLeft(6, '0');
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
