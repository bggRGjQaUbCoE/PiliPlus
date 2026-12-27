import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.script);

  final FutureOr<ResponseBody> Function(RequestOptions options, int call)
  script;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls++;
    return Future.sync(() => script(options, calls));
  }

  @override
  void close({bool force = false}) {}
}

Dio _testDio(_ScriptedAdapter adapter, {int retryCount = 2}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'))
    ..httpClientAdapter = adapter;
  dio.interceptors.add(RetryInterceptor(dio, retryCount, 1));
  return dio;
}

void main() {
  group('isRetryableRequest', () {
    test('幂等方法默认可重试', () {
      for (final method in ['GET', 'HEAD', 'OPTIONS', 'get']) {
        expect(
          isRetryableRequest(RequestOptions(path: '/', method: method)),
          isTrue,
          reason: method,
        );
      }
    });

    test('写方法默认不可重试', () {
      for (final method in ['POST', 'PUT', 'DELETE', 'PATCH']) {
        expect(
          isRetryableRequest(RequestOptions(path: '/', method: method)),
          isFalse,
          reason: method,
        );
      }
    });

    test('显式 extra[retryable]=true 才允许写请求重试', () {
      expect(
        isRetryableRequest(
          RequestOptions(
            path: '/',
            method: 'POST',
            extra: {'retryable': true},
          ),
        ),
        isTrue,
      );
      expect(
        isRetryableRequest(
          RequestOptions(
            path: '/',
            method: 'POST',
            extra: {'retryable': false},
          ),
        ),
        isFalse,
      );
    });
  });

  group('RetryInterceptor', () {
    test('POST 连接失败不会重发', () async {
      final adapter = _ScriptedAdapter(
        (options, call) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'connection refused',
        ),
      );
      final dio = _testDio(adapter);

      await expectLater(
        dio.post('/danmaku', data: {'msg': 'hi'}),
        throwsA(isA<DioException>()),
      );
      expect(adapter.calls, 1);
    });

    test('GET 连接失败会按配置重试', () async {
      final adapter = _ScriptedAdapter(
        (options, call) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'connection refused',
        ),
      );
      final dio = _testDio(adapter, retryCount: 2);

      await expectLater(
        dio.get('/video'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.calls, 3);
    });

    test('POST 显式标记 retryable 后会重试', () async {
      final adapter = _ScriptedAdapter(
        (options, call) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'connection refused',
        ),
      );
      final dio = _testDio(adapter, retryCount: 1);

      await expectLater(
        dio.post('/safe', options: Options(extra: {'retryable': true})),
        throwsA(isA<DioException>()),
      );
      expect(adapter.calls, 2);
    });
  });
}
