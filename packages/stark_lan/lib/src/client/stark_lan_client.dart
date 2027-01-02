import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../auth/credential_store.dart';
import '../auth/paired_device.dart';
import '../auth/pairing_client.dart';
import '../discovery/lan_discovery.dart';
import '../exceptions/stark_lan_exceptions.dart';
import '../routing/cloud_fallback_policy.dart';
import '../security/pinned_tls_http_client.dart';

/// A `package:http` [http.BaseClient] that connects to a paired StarkLAN host
/// over pinned local HTTPS, handles IP changes via [LanDiscovery], refreshes
/// expired tokens, and optionally falls back to a configured cloud endpoint.
class StarkLanClient extends http.BaseClient {
  /// Creates a [StarkLanClient] for [deviceId].
  StarkLanClient({
    required this.deviceId,
    required CredentialStore credentialStore,
    required LanDiscovery discovery,
    PairingClient? pairingClient,
    CloudFallbackPolicy cloudFallbackPolicy = CloudFallbackPolicy.disabled,
    PinnedClientFactory? pinnedClientFactory,
    http.Client? cloudClient,
    this.requestTimeout = const Duration(seconds: 10),
    this.discoveryTimeout = const Duration(seconds: 4),
  })  : _credentialStore = credentialStore,
        _discovery = discovery,
        _pairingClient = pairingClient ??
            PairingClient(
              credentialStore: credentialStore,
              discovery: discovery,
              clientFactory: pinnedClientFactory,
            ),
        _cloudFallbackPolicy = cloudFallbackPolicy,
        _pinnedClientFactory = pinnedClientFactory ?? _defaultPinnedFactory,
        _cloudClient = cloudClient ?? http.Client();

  /// Target paired device identifier.
  final String deviceId;

  /// Timeout for individual HTTP requests.
  final Duration requestTimeout;

  /// Timeout for mDNS local host discovery.
  final Duration discoveryTimeout;

  final CredentialStore _credentialStore;
  final LanDiscovery _discovery;
  final PairingClient _pairingClient;
  final CloudFallbackPolicy _cloudFallbackPolicy;
  final PinnedClientFactory _pinnedClientFactory;
  final http.Client _cloudClient;

  final StreamController<StarkLanConnectionState> _stateController =
      StreamController<StarkLanConnectionState>.broadcast();

  StarkLanConnectionState _currentState = StarkLanConnectionState.disconnected;

  /// Current connectivity state.
  StarkLanConnectionState get currentState => _currentState;

  /// Broadcast stream of [StarkLanConnectionState] updates.
  Stream<StarkLanConnectionState> get connectionState =>
      _stateController.stream;

  void _emitState(StarkLanConnectionState next) {
    if (_currentState == next) return;
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  static http.Client _defaultPinnedFactory(
    String fingerprint, {
    void Function(String expected, String actual)? onPinMismatch,
  }) {
    final ioClient = PinnedTlsHttpClient.createIoHttpClient(
      expectedSha256Fingerprint: fingerprint,
      onPinMismatch: onPinMismatch,
    );
    return IOClient(ioClient);
  }

  /// Opens an authenticated, SHA-256 certificate-pinned [WebSocket]
  /// (`wss://`) connection to [path] on the paired local host.
  ///
  /// Automatically resolves the host via [LanDiscovery], handles IP-change
  /// re-discovery, and refreshes an expired token once if the upgrade fails.
  Future<WebSocket> connectWebSocket(
    Uri path, {
    Map<String, dynamic>? headers,
    Iterable<String>? protocols,
  }) async {
    final device = await _credentialStore.getDevice(deviceId);
    if (device == null) {
      _emitState(StarkLanConnectionState.disconnected);
      throw StarkLanUnauthorizedException('Device $deviceId is not paired.');
    }

    final host = await _resolveLocalHost(device);
    if (host == null) {
      _emitState(StarkLanConnectionState.disconnected);
      throw StarkLanUnavailableException(
        'Local device $deviceId is unreachable for WebSocket connection.',
      );
    }

    try {
      final ws = await _dialWebSocket(
        path,
        device,
        host,
        headers: headers,
        protocols: protocols,
      );
      _emitState(StarkLanConnectionState.connectedLocal);
      return ws;
    } on WebSocketException catch (e) {
      if (e.message.contains('401')) {
        final refreshed = await _pairingClient.refreshToken(device, host: host);
        final ws = await _dialWebSocket(
          path,
          refreshed,
          host,
          headers: headers,
          protocols: protocols,
        );
        _emitState(StarkLanConnectionState.connectedLocal);
        return ws;
      }
      _emitState(StarkLanConnectionState.disconnected);
      rethrow;
    } on StarkLanPinMismatchException {
      _emitState(StarkLanConnectionState.disconnected);
      rethrow;
    }
  }

  Future<WebSocket> _dialWebSocket(
    Uri path,
    PairedDevice device,
    String host, {
    Map<String, dynamic>? headers,
    Iterable<String>? protocols,
  }) async {
    final wsUri = Uri(
      scheme: 'wss',
      host: host,
      port: device.port,
      path: path.path.isEmpty ? '/' : path.path,
      query: path.hasQuery ? path.query : null,
    );

    String? mismatchedExpected;
    String? mismatchedActual;
    final ioClient = PinnedTlsHttpClient.createIoHttpClient(
      expectedSha256Fingerprint: device.certificateFingerprint,
      connectionTimeout: requestTimeout,
      onPinMismatch: (expected, actual) {
        mismatchedExpected = expected;
        mismatchedActual = actual;
      },
    );

    final mergedHeaders = <String, dynamic>{
      if (headers != null) ...headers,
      'Authorization': 'Bearer ${device.accessToken}',
      'X-StarkLAN-Client': device.clientId,
    };

    try {
      return await WebSocket.connect(
        wsUri.toString(),
        headers: mergedHeaders,
        protocols: protocols,
        customClient: ioClient,
      ).timeout(requestTimeout);
    } on HandshakeException catch (e) {
      if (mismatchedExpected != null) {
        throw StarkLanPinMismatchException(
          'Server certificate SHA-256 fingerprint mismatch.',
          expectedFingerprint: mismatchedExpected!,
          actualFingerprint: mismatchedActual,
          cause: e,
        );
      }
      rethrow;
    }
  }

  /// Call when OS network conditions change (e.g. Wi-Fi switch or app resume)
  /// to invalidate cached local IPs and trigger re-discovery on next request.
  void notifyNetworkChanged() {
    _discovery.invalidateCache(deviceId);
    _emitState(StarkLanConnectionState.reconnecting);
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final device = await _credentialStore.getDevice(deviceId);
    if (device == null) {
      _emitState(StarkLanConnectionState.disconnected);
      throw StarkLanUnauthorizedException(
        'Device $deviceId is not paired.',
      );
    }

    // 1. Resolve local host via mDNS (or cached hint if discovery returns null).
    var resolvedHost = await _resolveLocalHost(device);
    if (resolvedHost == null) {
      return _handleLocalUnavailable(request);
    }

    // 2. Attempt local pinned HTTPS request (with IP-change re-discovery once).
    try {
      final response = await _sendLocal(request, device, resolvedHost);
      if (response.statusCode == 401) {
        final refreshed = await _pairingClient.refreshToken(
          device,
          host: resolvedHost,
        );
        return await _sendLocal(
          _cloneRequest(request, request.url),
          refreshed,
          resolvedHost,
        );
      }
      _emitState(StarkLanConnectionState.connectedLocal);
      return response;
    } on StarkLanPinMismatchException {
      _emitState(StarkLanConnectionState.disconnected);
      rethrow;
    } on SocketException catch (e) {
      // Host IP may have changed; invalidate cache and re-discover once.
      _discovery.invalidateCache(deviceId);
      _emitState(StarkLanConnectionState.reconnecting);
      final rediscovered = await _discovery.discoverDevice(
        deviceId,
        timeout: discoveryTimeout,
      );
      if (rediscovered != null && rediscovered.host != resolvedHost) {
        final updated = device.copyWith(lastKnownHost: rediscovered.host);
        await _credentialStore.saveDevice(updated);
        final retryResp = await _sendLocal(
          _cloneRequest(request, request.url),
          updated,
          rediscovered.host,
        );
        _emitState(StarkLanConnectionState.connectedLocal);
        return retryResp;
      }

      // If non-idempotent mutation may have been dispatched, do not duplicate.
      if (!CloudFallbackPolicy.isSafeToFallbackMethod(request.method)) {
        _emitState(StarkLanConnectionState.disconnected);
        throw StarkLanRequestAmbiguousException(
          'Local ${request.method} failed and cannot safely fall back to cloud.',
          e,
        );
      }
      return _handleLocalUnavailable(request, cause: e);
    } on TimeoutException catch (e) {
      if (!CloudFallbackPolicy.isSafeToFallbackMethod(request.method)) {
        _emitState(StarkLanConnectionState.disconnected);
        throw StarkLanRequestAmbiguousException(
          'Local ${request.method} timed out and cannot safely fall back to cloud.',
          e,
        );
      }
      return _handleLocalUnavailable(request, cause: e);
    }
  }

  Future<String?> _resolveLocalHost(PairedDevice device) async {
    _emitState(StarkLanConnectionState.discovering);
    final discovered = await _discovery.discoverDevice(
      deviceId,
      timeout: discoveryTimeout,
    );
    if (discovered != null) {
      if (discovered.host != device.lastKnownHost) {
        await _credentialStore.saveDevice(
          device.copyWith(lastKnownHost: discovered.host),
        );
      }
      return discovered.host;
    }
    return device.lastKnownHost;
  }

  Future<http.StreamedResponse> _sendLocal(
    http.BaseRequest original,
    PairedDevice device,
    String host,
  ) async {
    final targetUri = Uri(
      scheme: 'https',
      host: host,
      port: device.port,
      path: original.url.path.isEmpty ? '/' : original.url.path,
      query: original.url.hasQuery ? original.url.query : null,
    );

    final cloned = _cloneRequest(original, targetUri);
    cloned.headers['Authorization'] = 'Bearer ${device.accessToken}';
    cloned.headers['X-StarkLAN-Client'] = device.clientId;

    String? mismatchedExpected;
    String? mismatchedActual;

    final client = _pinnedClientFactory(
      device.certificateFingerprint,
      onPinMismatch: (expected, actual) {
        mismatchedExpected = expected;
        mismatchedActual = actual;
      },
    );

    var closeInFinally = true;
    try {
      final response = await client.send(cloned).timeout(requestTimeout);
      closeInFinally = false;
      final wrappedStream = response.stream.transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (data, sink) => sink.add(data),
          handleError: (error, stack, sink) {
            client.close();
            sink.addError(error, stack);
          },
          handleDone: (sink) {
            client.close();
            sink.close();
          },
        ),
      );
      return http.StreamedResponse(
        wrappedStream,
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } on HandshakeException catch (e) {
      if (mismatchedExpected != null) {
        throw StarkLanPinMismatchException(
          'Server certificate SHA-256 fingerprint mismatch.',
          expectedFingerprint: mismatchedExpected!,
          actualFingerprint: mismatchedActual,
          cause: e,
        );
      }
      rethrow;
    } finally {
      if (closeInFinally) {
        client.close();
      }
    }
  }

  Future<http.StreamedResponse> _handleLocalUnavailable(
    http.BaseRequest request, {
    Object? cause,
  }) async {
    if (!_cloudFallbackPolicy.isFallbackAllowed(request.url) ||
        !CloudFallbackPolicy.isSafeToFallbackMethod(request.method)) {
      _emitState(StarkLanConnectionState.disconnected);
      throw StarkLanUnavailableException(
        'Local device $deviceId is unreachable and cloud fallback is disallowed.',
        cause,
      );
    }

    final cloudBase = _cloudFallbackPolicy.cloudFallbackUri!;
    final cloudUri = cloudBase.resolveUri(
      Uri(
        path: request.url.path.isEmpty ? '/' : request.url.path,
        query: request.url.hasQuery ? request.url.query : null,
      ),
    );
    _emitState(StarkLanConnectionState.connectedCloud);
    final cloned = _cloneRequest(request, cloudUri);
    return _cloudClient.send(cloned).timeout(requestTimeout);
  }

  http.BaseRequest _cloneRequest(http.BaseRequest original, Uri targetUri) {
    final copy = http.Request(original.method, targetUri);
    copy.headers.addAll(original.headers);
    copy.followRedirects = original.followRedirects;
    copy.maxRedirects = original.maxRedirects;
    copy.persistentConnection = original.persistentConnection;
    if (original is http.Request) {
      copy.bodyBytes = original.bodyBytes;
    }
    return copy;
  }

  @override
  void close() {
    _cloudClient.close();
    _stateController.close();
    super.close();
  }
}
