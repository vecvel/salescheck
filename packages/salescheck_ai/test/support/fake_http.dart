import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A canned HTTP response.
class FakeResponse {
  final int status;
  final Object? body;
  final Map<String, String> headers;
  const FakeResponse(this.status, this.body, {this.headers = const {}});
}

/// Records requests and answers them from [handler]; never touches the
/// network.
class FakeHttp implements HttpClientAdapter {
  final FakeResponse Function(RequestOptions request) handler;
  final List<RequestOptions> requests = [];

  FakeHttp(this.handler);

  /// Always answers [body] with status [status].
  factory FakeHttp.reply(
    Object? body, {
    int status = 200,
    Map<String, String> headers = const {},
  }) => FakeHttp((_) => FakeResponse(status, body, headers: headers));

  RequestOptions get last => requests.last;

  Map<String, Object?> get lastBody =>
      (last.data as Map).cast<String, Object?>();

  Dio get dio => Dio()..httpClientAdapter = this;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final r = handler(options);
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        for (final h in r.headers.entries) h.key: [h.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
