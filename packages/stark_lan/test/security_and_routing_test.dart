import 'package:stark_lan/stark_lan.dart';
import 'package:test/test.dart';

void main() {
  group('CloudFallbackPolicy', () {
    test('disabled policy never allows fallback', () {
      const policy = CloudFallbackPolicy.disabled;
      expect(policy.isEnabled, isFalse);
      expect(
        policy.isFallbackAllowed(Uri.parse('/api/status'), allowOverride: true),
        isFalse,
      );
    });

    test('blocks sensitive path prefixes even when allowByDefault is true', () {
      final policy = CloudFallbackPolicy(
        cloudFallbackUri: Uri.parse('https://example.com'),
        allowByDefault: true,
        sensitivePathPrefixes: const ['/local-only', '/keys'],
      );

      expect(policy.isFallbackAllowed(Uri.parse('/api/public')), isTrue);
      expect(
        policy.isFallbackAllowed(
          Uri.parse('/local-only/secret'),
          allowOverride: true,
        ),
        isFalse,
      );
      expect(policy.isFallbackAllowed(Uri.parse('/keys/export')), isFalse);
    });

    test('prevents duplicate POST fallback unless marked idempotent', () {
      expect(CloudFallbackPolicy.isSafeToFallbackMethod('GET'), isTrue);
      expect(CloudFallbackPolicy.isSafeToFallbackMethod('HEAD'), isTrue);
      expect(CloudFallbackPolicy.isSafeToFallbackMethod('OPTIONS'), isTrue);

      expect(CloudFallbackPolicy.isSafeToFallbackMethod('POST'), isFalse);
      expect(CloudFallbackPolicy.isSafeToFallbackMethod('PUT'), isFalse);
      expect(CloudFallbackPolicy.isSafeToFallbackMethod('DELETE'), isFalse);
      expect(
        CloudFallbackPolicy.isSafeToFallbackMethod('POST', idempotent: true),
        isTrue,
      );
    });
  });

  group('PinnedTlsHttpClient', () {
    test('constantTimeEquals compares accurately', () {
      expect(PinnedTlsHttpClient.constantTimeEquals('abcd', 'abcd'), isTrue);
      expect(PinnedTlsHttpClient.constantTimeEquals('abcd', 'abce'), isFalse);
      expect(PinnedTlsHttpClient.constantTimeEquals('abcd', 'abc'), isFalse);
    });
  });
}
