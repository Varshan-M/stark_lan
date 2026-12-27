import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';

/// Holds a generated or loaded TLS certificate, private key, and SHA-256
/// DER fingerprint.
class StarkLanCertBundle {
  /// Creates a [StarkLanCertBundle].
  const StarkLanCertBundle({
    required this.certificatePem,
    required this.privateKeyPem,
    required this.sha256Fingerprint,
  });

  /// PEM-encoded X.509 certificate.
  final String certificatePem;

  /// PEM-encoded ECDSA private key.
  final String privateKeyPem;

  /// Lowercase 64-character SHA-256 hex digest of the DER-encoded certificate.
  final String sha256Fingerprint;

  /// Creates a `dart:io` [SecurityContext] configured with this certificate
  /// and private key.
  SecurityContext toSecurityContext() {
    return SecurityContext()
      ..useCertificateChainBytes(utf8.encode(certificatePem))
      ..usePrivateKeyBytes(utf8.encode(privateKeyPem));
  }
}

/// Generates self-signed ECDSA P-256 certificates for `stark_lan_cli`.
class CertManager {
  const CertManager._();

  /// Generates an ephemeral self-signed ECDSA P-256 certificate valid for
  /// [validityDays] and computes its exact SHA-256 DER fingerprint.
  static StarkLanCertBundle generateSelfSigned({
    String commonName = 'starklan.local',
    int validityDays = 365,
    List<String> subjectAlternativeNames = const <String>[
      'localhost',
      '127.0.0.1',
    ],
  }) {
    final pair = CryptoUtils.generateEcKeyPair(curve: 'prime256v1');
    final privKey = pair.privateKey as ECPrivateKey;
    final pubKey = pair.publicKey as ECPublicKey;

    final dn = <String, String>{'CN': commonName, 'O': 'StarkLAN'};
    final csrPem = X509Utils.generateEccCsrPem(dn, privKey, pubKey);
    final certPem = X509Utils.generateSelfSignedCertificate(
      privKey,
      csrPem,
      validityDays,
      sans: subjectAlternativeNames,
    );

    final derBytes = _extractDerFromPem(certPem);
    final fingerprint = sha256.convert(derBytes).toString().toLowerCase();

    return StarkLanCertBundle(
      certificatePem: certPem,
      privateKeyPem: CryptoUtils.encodeEcPrivateKeyToPem(privKey),
      sha256Fingerprint: fingerprint,
    );
  }

  static List<int> _extractDerFromPem(String pem) {
    final lines = pem
        .split(RegExp(r'\r?\n'))
        .where((line) => line.isNotEmpty && !line.startsWith('-----'))
        .join();
    return base64.decode(lines);
  }
}
