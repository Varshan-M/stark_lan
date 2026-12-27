import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:stark_lan/stark_lan.dart';

/// Thin Dio [HttpClientAdapter] that delegates all TLS pinning, mDNS
/// discovery, authentication, token refresh, and safe cloud fallback to
/// [StarkLanClient].
class StarkLanDioAdapter implements HttpClientAdapter {
  /// Creates a [StarkLanDioAdapter] backed by [client].
  StarkLanDioAdapter(this.client, {this.closeClientOnClose = true});

  /// Underlying [StarkLanClient] handling all security and routing.
  final StarkLanClient client;

  /// Whether [close] should also close [client].
  final bool closeClientOnClose;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = http.Request(options.method, options.uri);
    options.headers.forEach((key, value) {
      if (value != null) {
        request.headers[key] = value.toString();
      }
    });
    request.followRedirects = options.followRedirects;
    request.maxRedirects = options.maxRedirects;

    if (requestStream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in requestStream) {
        builder.add(chunk);
      }
      request.bodyBytes = builder.takeBytes();
    }

    final sendFuture = client.send(request);
    final http.StreamedResponse response;
    if (cancelFuture != null) {
      response = await Future.any<http.StreamedResponse>(
        <Future<http.StreamedResponse>>[
          sendFuture,
          cancelFuture.then<http.StreamedResponse>(
            (_) => throw DioException.requestCancelled(
              requestOptions: options,
              reason: 'Request cancelled',
            ),
          ),
        ],
      );
    } else {
      response = await sendFuture;
    }

    final dioHeaders = <String, List<String>>{};
    response.headers.forEach((key, value) {
      dioHeaders[key] = <String>[value];
    });

    return ResponseBody(
      response.stream.map(
        (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
      ),
      response.statusCode,
      headers: dioHeaders,
      statusMessage: response.reasonPhrase,
    );
  }

  @override
  void close({bool force = false}) {
    if (closeClientOnClose) {
      client.close();
    }
  }
}
