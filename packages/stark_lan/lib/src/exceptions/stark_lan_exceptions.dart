/// Base exception for all errors thrown by the `stark_lan` SDK.
sealed class StarkLanException implements Exception {
  /// Creates a [StarkLanException] with a human-readable [message] and optional [cause].
  const StarkLanException(this.message, [this.cause]);

  /// Human-readable description of the error.
  final String message;

  /// Underlying error or stack cause, if any.
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType: $message${cause != null ? ' ($cause)' : ''}';
}

/// Thrown when a pairing URI, QR payload, or PIN exchange is invalid or expired.
final class StarkLanPairingException extends StarkLanException {
  /// Creates a [StarkLanPairingException].
  const StarkLanPairingException(super.message, [super.cause]);
}

/// Thrown when a server's TLS certificate SHA-256 fingerprint does not match
/// the expected pinned fingerprint.
final class StarkLanPinMismatchException extends StarkLanException {
  /// Creates a [StarkLanPinMismatchException].
  const StarkLanPinMismatchException(
    String message, {
    required this.expectedFingerprint,
    this.actualFingerprint,
    Object? cause,
  }) : super(message, cause);

  /// The expected normalized SHA-256 hex fingerprint.
  final String expectedFingerprint;

  /// The observed certificate SHA-256 hex fingerprint, if available.
  final String? actualFingerprint;
}

/// Thrown when too many invalid PIN or pairing attempts trigger rate limiting.
final class StarkLanRateLimitedException extends StarkLanException {
  /// Creates a [StarkLanRateLimitedException].
  const StarkLanRateLimitedException(
    String message, {
    this.retryAfter,
    Object? cause,
  }) : super(message, cause);

  /// Suggested duration to wait before retrying, if provided by the server.
  final Duration? retryAfter;
}

/// Thrown when the client's access token is missing, expired, or revoked.
final class StarkLanUnauthorizedException extends StarkLanException {
  /// Creates a [StarkLanUnauthorizedException].
  const StarkLanUnauthorizedException(super.message, [super.cause]);
}

/// Thrown when the local service is unreachable and cloud fallback is disabled
/// or disallowed for the request.
final class StarkLanUnavailableException extends StarkLanException {
  /// Creates a [StarkLanUnavailableException].
  const StarkLanUnavailableException(super.message, [super.cause]);
}

/// Thrown when local discovery or connection suggests Wi-Fi AP/Client Isolation
/// is blocking device-to-device traffic on the same network.
final class StarkLanClientIsolationException extends StarkLanException {
  /// Creates a [StarkLanClientIsolationException].
  const StarkLanClientIsolationException(super.message, [super.cause]);
}

/// Thrown when a non-idempotent request (e.g. `POST`) fails after dispatch and
/// cannot safely fall back to the cloud without risking duplicate execution.
final class StarkLanRequestAmbiguousException extends StarkLanException {
  /// Creates a [StarkLanRequestAmbiguousException].
  const StarkLanRequestAmbiguousException(super.message, [super.cause]);
}
