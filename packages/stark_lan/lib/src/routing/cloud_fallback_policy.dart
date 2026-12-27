import 'package:meta/meta.dart';

/// Current connectivity state of a StarkLAN client.
enum StarkLanConnectionState {
  /// Actively searching for the paired host on the local network.
  discovering,

  /// Connected to the paired host over pinned local HTTPS.
  connectedLocal,

  /// Local host is unavailable; routing allowed requests to cloud fallback.
  connectedCloud,

  /// Neither local nor cloud connection is available.
  disconnected,

  /// Network conditions changed; re-resolving local host.
  reconnecting,
}

/// Policy governing optional cloud fallback behavior.
///
/// By default, cloud fallback is disabled ([cloudFallbackUri] is `null`), and
/// sensitive requests or non-idempotent mutations are never silently sent to
/// the cloud.
@immutable
class CloudFallbackPolicy {
  /// Creates a [CloudFallbackPolicy].
  const CloudFallbackPolicy({
    this.cloudFallbackUri,
    this.allowByDefault = false,
    this.sensitivePathPrefixes = const <String>[],
  });

  /// Disabled policy: local connectivity only.
  static const CloudFallbackPolicy disabled = CloudFallbackPolicy();

  /// Optional developer-configured cloud base URI.
  final Uri? cloudFallbackUri;

  /// Whether requests are allowed to fall back to [cloudFallbackUri] by default
  /// when local connectivity is unavailable.
  final bool allowByDefault;

  /// Path prefixes (e.g. `/local-secrets`) that must never be sent to cloud.
  final List<String> sensitivePathPrefixes;

  /// Whether cloud fallback is configured at all.
  bool get isEnabled => cloudFallbackUri != null;

  /// Returns `true` if [requestUri] may fall back to the cloud when local
  /// connectivity is unavailable.
  bool isFallbackAllowed(Uri requestUri, {bool? allowOverride}) {
    if (!isEnabled) return false;
    final path = requestUri.path;
    for (final prefix in sensitivePathPrefixes) {
      if (path.startsWith(prefix)) return false;
    }
    return allowOverride ?? allowByDefault;
  }

  /// Returns `true` if an HTTP [method] can be safely retried across a route
  /// boundary without risking duplicate side effects.
  static bool isSafeToFallbackMethod(
    String method, {
    bool idempotent = false,
  }) {
    if (idempotent) return true;
    switch (method.toUpperCase()) {
      case 'GET':
      case 'HEAD':
      case 'OPTIONS':
        return true;
      default:
        return false;
    }
  }
}
