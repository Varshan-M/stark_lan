import 'package:stark_lan/stark_lan.dart';
import 'package:test/test.dart';

void main() {
  const validFp =
      '9f4a221100bcdeff1234567890abcdef1234567890abcdef1234567890abcd08';

  group('PairingPayload', () {
    test('parses valid starklan://pair URI and normalizes fingerprint', () {
      const colonFp =
          '9F:4A:22:11:00:BC:DE:FF:12:34:56:78:90:AB:CD:EF:12:34:56:78:90:AB:CD:EF:12:34:56:78:90:AB:CD:08';
      final raw =
          'starklan://pair?v=1&id=dev-123&fp=$colonFp&code=otp-xyz&port=8443&name=MyLaptop';

      final payload = PairingPayload.parse(raw);

      expect(payload.version, 1);
      expect(payload.deviceId, 'dev-123');
      expect(payload.certificateFingerprint, validFp);
      expect(payload.oneTimeCode, 'otp-xyz');
      expect(payload.port, 8443);
      expect(payload.deviceName, 'MyLaptop');

      final roundTrip = PairingPayload.parse(payload.toUri().toString());
      expect(roundTrip.deviceId, payload.deviceId);
      expect(roundTrip.certificateFingerprint, validFp);
      expect(roundTrip.oneTimeCode, payload.oneTimeCode);
      expect(roundTrip.port, payload.port);
    });

    test('rejects invalid scheme or host', () {
      expect(
        () => PairingPayload.parse(
          'https://pair?id=dev-1&fp=$validFp&code=abc&port=8443',
        ),
        throwsA(isA<StarkLanPairingException>()),
      );
      expect(
        () => PairingPayload.parse(
          'starklan://other?id=dev-1&fp=$validFp&code=abc&port=8443',
        ),
        throwsA(isA<StarkLanPairingException>()),
      );
    });

    test('rejects missing required query parameters', () {
      expect(
        () => PairingPayload.parse('starklan://pair?id=dev-1&fp=$validFp'),
        throwsA(isA<StarkLanPairingException>()),
      );
    });

    test('rejects invalid fingerprint length or non-hex characters', () {
      expect(
        () => PairingPayload(
          deviceId: 'dev-1',
          certificateFingerprint: 'abcd1234',
          oneTimeCode: 'otp-1',
          port: 8443,
        ),
        throwsA(isA<StarkLanPairingException>()),
      );
      expect(
        () => PairingPayload(
          deviceId: 'dev-1',
          certificateFingerprint: 'z' * 64,
          oneTimeCode: 'otp-1',
          port: 8443,
        ),
        throwsA(isA<StarkLanPairingException>()),
      );
    });

    test('rejects out-of-range port and unsupported version', () {
      expect(
        () => PairingPayload(
          deviceId: 'dev-1',
          certificateFingerprint: validFp,
          oneTimeCode: 'otp-1',
          port: 70000,
        ),
        throwsA(isA<StarkLanPairingException>()),
      );
      expect(
        () => PairingPayload(
          version: 2,
          deviceId: 'dev-1',
          certificateFingerprint: validFp,
          oneTimeCode: 'otp-1',
          port: 8443,
        ),
        throwsA(isA<StarkLanPairingException>()),
      );
    });
  });
}
