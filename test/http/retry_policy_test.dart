import 'dart:typed_data';

import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailingAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls++;
    return Future.error(
      DioException(requestOptions: options, type: .sendTimeout),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  for (final (method, retryable, calls) in [
    ('GET', null, 3),
    ('head', null, 3),
    ('OPTIONS', null, 3),
    ('POST', null, 1),
    ('POST', false, 1),
    ('POST', true, 3),
    ('PUT', null, 1),
    ('PATCH', null, 1),
    ('DELETE', null, 1),
  ]) {
    test('$method / retryable=$retryable', () async {
      final adapter = _FailingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio, 2, 0));
      final options = RequestOptions(
        path: 'https://example.invalid/',
        method: method,
        extra: {'retryable': ?retryable},
      );
      await expectLater(
        dio.fetch<void>(options),
        throwsA(isA<DioException>()),
      );
      expect(adapter.calls, calls);
    });
  }
}
