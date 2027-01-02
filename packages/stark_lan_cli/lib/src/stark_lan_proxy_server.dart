import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:stark_lan/stark_lan.dart';

import 'cert_manager.dart';
import 'pairing_registry.dart';

/// Strict HTTPS reverse proxy for `stark_lan_cli`.
///
/// Only forwards authenticated requests to the configured localhost [targetUri],
/// handles ephemeral QR/PIN pairing at `/__starklan/pair`, and supports token
/// rotation at `/__starklan/token/refresh`.
class StarkLanProxyServer {
  /// Creates a [StarkLanProxyServer].
  ///
  /// Throws [ArgumentError] if [targetUri] is not a loopback address and
  /// [allowNonLoopbackTarget] is `false`.
  StarkLanProxyServer({
    required this.deviceId,
    required this.deviceName,
    required this.targetUri,
    required this.certBundle,
    PairingRegistry? registry,
    this.allowNonLoopbackTarget = false,
  }) : registry = registry ?? PairingRegistry() {
    _validateTarget(targetUri, allowNonLoopbackTarget);
  }

  /// Stable host device ID.
  final String deviceId;

  /// Human-readable host device name.
  final String deviceName;

  /// Local HTTP service URL to forward authenticated traffic to.
  final Uri targetUri;

  /// TLS certificate bundle used for HTTPS binding.
  final StarkLanCertBundle certBundle;

  /// Pairing, token, and rate-limit registry.
  final PairingRegistry registry;

  /// Whether non-loopback [targetUri] hosts are permitted.
  final bool allowNonLoopbackTarget;

  HttpServer? _server;
  final HttpClient _forwardClient = HttpClient();

  /// Active bound port, or `null` if not started.
  int? get port => _server?.port;

  static void _validateTarget(Uri uri, bool allowNonLoopback) {
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw ArgumentError.value(
        uri,
        'targetUri',
        'Target scheme must be http or https.',
      );
    }
    if (!allowNonLoopback) {
      final host = uri.host.toLowerCase();
      const loopbackHosts = <String>{'127.0.0.1', 'localhost', '::1'};
      if (!loopbackHosts.contains(host)) {
        throw ArgumentError.value(
          uri,
          'targetUri',
          'Reverse proxy target must be a loopback address (127.0.0.1, localhost, ::1).',
        );
      }
    }
  }

  /// Starts the HTTPS proxy server on [bindAddress] and [port] (`0` for
  /// ephemeral port).
  Future<int> start({
    InternetAddress? bindAddress,
    int port = 8443,
  }) async {
    final address = bindAddress ?? InternetAddress.anyIPv4;
    _server = await HttpServer.bindSecure(
      address,
      port,
      certBundle.toSecurityContext(),
    );
    _server!.listen(_handleRequest);
    return _server!.port;
  }

  /// Creates a new one-time pairing session and returns its `starklan://pair`
  /// URI and 6-digit PIN.
  ({Uri pairingUri, String pin, DateTime expiresAt}) createPairingUri({
    String? hostHint,
  }) {
    final session = registry.createPairingSession();
    final payload = PairingPayload(
      deviceId: deviceId,
      certificateFingerprint: certBundle.sha256Fingerprint,
      oneTimeCode: session.qrCode,
      port: port ?? 8443,
      hostHint: hostHint,
    );
    return (
      pairingUri: payload.toUri(),
      pin: session.pin,
      expiresAt: session.expiresAt,
    );
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;

      if (path == '/__starklan/pair') {
        await _handlePair(request);
        return;
      }

      if (path == '/__starklan/token/refresh') {
        await _handleRefresh(request);
        return;
      }

      if (path.startsWith('/__starklan/')) {
        await _writeJson(
            request.response, HttpStatus.notFound, <String, dynamic>{
          'error': 'Unknown StarkLAN control endpoint.',
        });
        return;
      }

      final client = registry.authenticate(
        authorizationHeader:
            request.headers.value(HttpHeaders.authorizationHeader),
        clientIdHeader: request.headers.value('x-starklan-client'),
      );
      if (client == null) {
        await _writeJson(
          request.response,
          HttpStatus.unauthorized,
          <String, dynamic>{
            'error': 'Unauthorized or revoked StarkLAN client.'
          },
        );
        return;
      }

      if (WebSocketTransformer.isUpgradeRequest(request)) {
        await _forwardWebSocket(request);
        return;
      }

      await _forwardToTarget(request);
    } catch (e) {
      await _writeJson(
        request.response,
        HttpStatus.badGateway,
        <String, dynamic>{'error': 'Proxy error: $e'},
      );
    }
  }

  Future<void> _handlePair(HttpRequest request) async {
    if (request.method != 'POST') {
      await _writeJson(
        request.response,
        HttpStatus.methodNotAllowed,
        <String, dynamic>{'error': 'Method not allowed.'},
      );
      return;
    }

    final bodyText = await utf8.decoder.bind(request).join();
    final Map<String, dynamic> body;
    try {
      body = jsonDecode(bodyText) as Map<String, dynamic>;
    } catch (_) {
      await _writeJson(
        request.response,
        HttpStatus.badRequest,
        <String, dynamic>{'error': 'Invalid JSON body.'},
      );
      return;
    }

    final code = body['pairingCode'] as String? ?? '';
    final clientName = body['clientName'] as String? ?? '';
    final remoteIp = request.connectionInfo?.remoteAddress.address ?? 'unknown';

    final result = registry.attemptPairing(
      code: code,
      clientName: clientName,
      remoteIp: remoteIp,
    );

    switch (result) {
      case PairingSuccess(:final client):
        await _writeJson(request.response, HttpStatus.ok, <String, dynamic>{
          'deviceId': deviceId,
          'clientId': client.clientId,
          'accessToken': client.accessToken,
          'refreshToken': client.refreshToken,
          'deviceName': deviceName,
        });
      case PairingRateLimited(:final retryAfterSeconds):
        request.response.headers.set('Retry-After', '$retryAfterSeconds');
        await _writeJson(
          request.response,
          HttpStatus.tooManyRequests,
          <String, dynamic>{
            'error': 'Too many pairing attempts.',
            'retryAfterSeconds': retryAfterSeconds,
          },
        );
      case PairingRejected(:final reason, :final statusCode):
        await _writeJson(
          request.response,
          statusCode,
          <String, dynamic>{'error': reason},
        );
    }
  }

  Future<void> _handleRefresh(HttpRequest request) async {
    if (request.method != 'POST') {
      await _writeJson(
        request.response,
        HttpStatus.methodNotAllowed,
        <String, dynamic>{'error': 'Method not allowed.'},
      );
      return;
    }

    final bodyText = await utf8.decoder.bind(request).join();
    final Map<String, dynamic> body;
    try {
      body = jsonDecode(bodyText) as Map<String, dynamic>;
    } catch (_) {
      await _writeJson(
        request.response,
        HttpStatus.badRequest,
        <String, dynamic>{'error': 'Invalid JSON body.'},
      );
      return;
    }

    final clientId = body['clientId'] as String? ?? '';
    final refreshToken = body['refreshToken'] as String? ?? '';

    final updated = registry.rotateTokens(
      clientId: clientId,
      refreshToken: refreshToken,
    );

    if (updated == null) {
      await _writeJson(
        request.response,
        HttpStatus.unauthorized,
        <String, dynamic>{'error': 'Invalid refresh token or revoked client.'},
      );
      return;
    }

    await _writeJson(request.response, HttpStatus.ok, <String, dynamic>{
      'accessToken': updated.accessToken,
      'refreshToken': updated.refreshToken,
    });
  }

  Future<void> _forwardWebSocket(HttpRequest request) async {
    final wsScheme = targetUri.scheme == 'https' ? 'wss' : 'ws';
    final forwardUri = Uri(
      scheme: wsScheme,
      host: targetUri.host,
      port: targetUri.port,
      path: request.uri.path,
      query: request.uri.hasQuery ? request.uri.query : null,
    );

    final upstream = await WebSocket.connect(forwardUri.toString());
    final downstream = await WebSocketTransformer.upgrade(request);

    final sub1 = downstream.listen(
      upstream.add,
      onDone: upstream.close,
      onError: (_) => upstream.close(),
    );
    final sub2 = upstream.listen(
      downstream.add,
      onDone: downstream.close,
      onError: (_) => downstream.close(),
    );

    await Future.wait<void>(<Future<void>>[
      sub1.asFuture<void>().catchError((_) {}),
      sub2.asFuture<void>().catchError((_) {}),
    ]);
  }

  Future<void> _forwardToTarget(HttpRequest request) async {
    // Strictly construct target URI from configured targetUri (no open proxy).
    final forwardUri = Uri(
      scheme: targetUri.scheme,
      host: targetUri.host,
      port: targetUri.port,
      path: request.uri.path,
      query: request.uri.hasQuery ? request.uri.query : null,
    );

    final outReq = await _forwardClient.openUrl(request.method, forwardUri);
    request.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower == HttpHeaders.hostHeader ||
          lower == HttpHeaders.authorizationHeader ||
          lower == 'x-starklan-client') {
        return;
      }
      for (final value in values) {
        outReq.headers.add(name, value);
      }
    });

    await request.cast<List<int>>().pipe(outReq);
    final inResp = await outReq.close();

    request.response.statusCode = inResp.statusCode;
    inResp.headers.forEach((name, values) {
      if (name.toLowerCase() == HttpHeaders.transferEncodingHeader) return;
      for (final value in values) {
        request.response.headers.add(name, value);
      }
    });

    await inResp.pipe(request.response);
  }

  Future<void> _writeJson(
    HttpResponse response,
    int statusCode,
    Map<String, dynamic> payload,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(payload));
    await response.close();
  }

  /// Stops the proxy server and closes forwarding sockets.
  Future<void> stop() async {
    _forwardClient.close(force: true);
    await _server?.close(force: true);
    _server = null;
  }
}
