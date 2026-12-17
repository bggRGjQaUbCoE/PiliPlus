import 'package:PiliPlus/http/init.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

RequestOptions _options({
  ResponseType responseType = ResponseType.json,
  Map<String, dynamic> extra = const {},
}) => RequestOptions(path: '/api', responseType: responseType, extra: extra);

void main() {
  group('Request.normalizeResponse', () {
    test('String body becomes a format-error map', () {
      final normalized = Request.normalizeResponse(
        Response(
          data: '<html>portal</html>',
          statusCode: 200,
          requestOptions: _options(),
        ),
      );
      expect(normalized.data, {'code': -1, 'message': '响应格式异常'});
      expect(normalized.statusCode, 200);
    });

    test('List body becomes a format-error map', () {
      final normalized = Request.normalizeResponse(
        Response(data: [1, 2, 3], requestOptions: _options()),
      );
      expect(normalized.data, {'code': -1, 'message': '响应格式异常'});
    });

    test('empty body becomes a format-error map', () {
      final normalized = Request.normalizeResponse(
        Response(data: '', requestOptions: _options()),
      );
      expect(normalized.data, {'code': -1, 'message': '响应格式异常'});
    });

    test('statusCode, headers and requestOptions are preserved', () {
      final options = _options();
      final headers = Headers.fromMap({
        'retry-after': ['3'],
      });
      final normalized = Request.normalizeResponse(
        Response(
          data: 'oops',
          statusCode: 502,
          statusMessage: 'Bad Gateway',
          headers: headers,
          requestOptions: options,
        ),
      );
      expect(normalized.statusCode, 502);
      expect(normalized.statusMessage, 'Bad Gateway');
      expect(normalized.headers.value('retry-after'), '3');
      expect(normalized.requestOptions, same(options));
    });

    test('Map body is left untouched', () {
      final data = {'code': 0, 'data': 1};
      final normalized = Request.normalizeResponse(
        Response(data: data, statusCode: 200, requestOptions: _options()),
      );
      expect(normalized.data, same(data));
    });

    test('ResponseType.plain is exempt', () {
      final normalized = Request.normalizeResponse(
        Response(
          data: 'plain text',
          requestOptions: _options(responseType: ResponseType.plain),
        ),
      );
      expect(normalized.data, 'plain text');
    });

    test('ResponseType.bytes is exempt', () {
      final bytes = [1, 2, 3];
      final normalized = Request.normalizeResponse(
        Response(
          data: bytes,
          requestOptions: _options(responseType: ResponseType.bytes),
        ),
      );
      expect(normalized.data, bytes);
    });

    test('extra allowNonMap is exempt for String', () {
      final normalized = Request.normalizeResponse(
        Response(
          data: 'text',
          requestOptions: _options(extra: {'allowNonMap': true}),
        ),
      );
      expect(normalized.data, 'text');
    });

    test('extra allowNonMap is exempt for List', () {
      final data = [1, 2, 3];
      final normalized = Request.normalizeResponse(
        Response(
          data: data,
          requestOptions: _options(extra: {'allowNonMap': true}),
        ),
      );
      expect(normalized.data, same(data));
    });
  });

  group('Request.dioErrorResponse', () {
    test('HTTP 4xx JSON body keeps its risk-control code', () async {
      final options = _options();
      final normalized = await Request.dioErrorResponse(
        DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response(
            data: {'code': -352, 'message': '风控校验失败'},
            statusCode: 412,
            headers: Headers.fromMap({
              'retry-after': ['3'],
            }),
            requestOptions: options,
          ),
        ),
      );
      expect(normalized.statusCode, 412);
      expect(normalized.data['code'], -352);
      expect(normalized.data['message'], '风控校验失败');
      expect(normalized.headers.value('retry-after'), '3');
      expect(normalized.requestOptions.extra['dioErrorType'], 'badResponse');
    });

    test('non-Map body is kept under data and filled with code -1', () async {
      final options = _options();
      final normalized = await Request.dioErrorResponse(
        DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response(
            data: '<html>blocked</html>',
            statusCode: 412,
            requestOptions: options,
          ),
        ),
      );
      expect(normalized.statusCode, 412);
      expect(normalized.data['code'], -1);
      expect(normalized.data['data'], '<html>blocked</html>');
      expect(normalized.data['message'], isNotEmpty);
    });

    test('cancel is distinguishable via dioErrorType and statusCode -1',
        () async {
      final options = _options();
      final normalized = await Request.dioErrorResponse(
        DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
        ),
      );
      expect(normalized.statusCode, -1);
      expect(normalized.data['code'], -1);
      expect(normalized.requestOptions.extra['dioErrorType'], 'cancel');
      expect(normalized.data['message'], '请求已被取消，请重新请求');
    });
  });
}
