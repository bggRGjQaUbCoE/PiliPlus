import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:dio/dio.dart';

/// 可脚本化的 [HttpClientAdapter]：记录调用次数并按序返回响应/抛错。
///
/// `close()` 之后镜像 `IOHttpClientAdapter` 的行为——在建连之前就抛
/// `StateError`，因此 `calls` 不会增长（代表没有产生网络请求）。
class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.script);

  /// `call` 从 1 开始计数。
  final FutureOr<ResponseBody> Function(RequestOptions options, int call)
  script;
  /// fetch 被调用次数（含被关闭拦截的调用）。
  int attempts = 0;

  /// 真正建连的次数（关闭后不再增长）。
  int calls = 0;
  bool closed = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    attempts++;
    if (closed) {
      throw StateError(
        "Can't establish connection after the adapter was closed.",
      );
    }
    calls++;
    return Future.sync(() => script(options, calls));
  }

  @override
  void close({bool force = false}) => closed = true;
}

/// 取出挂在 [dio] 上的重试拦截器，便于断言挂起的重试数。
RetryInterceptor retryInterceptorOf(Dio dio) =>
    dio.interceptors.whereType<RetryInterceptor>().first;

ResponseBody jsonBody(Map<String, dynamic> data, int statusCode) =>
    ResponseBody.fromString(
      jsonEncode(data),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Dio testDio(
  ScriptedAdapter adapter, {
  int retryCount = 2,
  int retryDelayMs = 50,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'))
    ..httpClientAdapter = adapter;
  if (retryCount != 0) {
    dio.interceptors.add(RetryInterceptor(dio, retryCount, retryDelayMs));
  }
  return dio;
}
