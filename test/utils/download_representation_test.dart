import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.code, this.headers, this.bytes);
  final int code;
  final Map<String, List<String>> headers;
  final List<int>? bytes;
  final cancelled = Completer<void>();
  final requests = <RequestOptions>[];
  void Function()? beforeResponse;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    beforeResponse?.call();
    final source = StreamController<Uint8List>(onCancel: cancelled.complete);
    if (bytes case final data?) {
      source.add(Uint8List.fromList(data));
      unawaited(source.close());
    }
    return ResponseBody(source.stream, code, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late File file;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pili-tracks-');
    file = await File('${dir.path}/video').writeAsBytes([1, 2]);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<RequestOptions> run(
    int code,
    DownloadStatus expected, {
    String? track,
    void Function()? beforeResponse,
    List<int>? bytes,
    Map<String, List<String>> headers = const {},
  }) async {
    final adapter = _Adapter(code, {
      'content-length': ['2'],
      ...headers,
    }, bytes)..beforeResponse = beforeResponse;
    final dio = Dio(BaseOptions(headers: {'accept-encoding': 'br, gzip'}))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(RetryInterceptor(dio, 3, 1));
    addTearDown(dio.close);
    final callbacks = <Object?>[];
    final manager = DownloadManager(
      url: 'https://example.invalid/video?token=renewed',
      path: file.path,
      client: dio,
      representation: track,
      onReceiveProgress: null,
      onDone: ([e]) => callbacks.add(e),
    );
    await manager.task.timeout(const Duration(seconds: 3));
    await adapter.cancelled.future.timeout(const Duration(seconds: 3));
    expect(callbacks, hasLength(1));
    expect(manager.status, expected);
    expect(adapter.requests.single.headers['accept-encoding'], 'identity');
    return adapter.requests.single;
  }

  for (final etag in [null, '"a"']) {
    test(
      '206 and 416 without repeated ETag respect saved size and If-Range ($etag)',
      () async {
        await file.writeAsBytes([]);
        await run(
          200,
          .failDownload,
          track: 'video',
          bytes: [1, 2],
          headers: {
            'content-length': ['4'],
            if (etag != null) 'etag': [etag],
          },
        );
        for (final (code, range, length) in [
          (416, 'bytes */2', '2'),
          (206, 'bytes 2-4/5', '3'),
          (206, 'bytes 1-3/4', '3'),
          (206, 'bytes 2-3/4', '1'),
        ]) {
          await run(
            code,
            .failDownload,
            track: 'video',
            headers: {
              'content-range': [range],
              'content-length': [length],
            },
          );
          expect(file.readAsBytesSync(), [1, 2]);
        }
        final partial = await run(
          206,
          .completed,
          track: 'video',
          bytes: [3, 4],
          headers: {
            'content-range': ['bytes 2-3/4'],
          },
        );
        expect(partial.headers['range'], 'bytes=2-');
        expect(partial.headers['if-range'], etag);
        expect(file.readAsBytesSync(), [1, 2, 3, 4]);
        if (etag != null) {
          await run(
            416,
            .failDownload,
            track: 'video',
            headers: {
              'content-range': ['bytes */4'],
              'etag': ['"b"'],
            },
          );
        }
        final complete = await run(
          416,
          .completed,
          track: 'video',
          headers: {
            'content-range': ['bytes */4'],
          },
        );
        expect(complete.headers['range'], 'bytes=4-');
        expect(complete.headers['if-range'], etag);
        await run(
          200,
          .completed,
          track: 'video',
          bytes: [9, 8],
          headers: {
            'etag': ['"b"'],
          },
        );
        expect(file.readAsBytesSync(), [9, 8]);
      },
    );
  }
  test('a weak validator is not sent as If-Range', () async {
    await file.writeAsBytes([]);
    await run(
      200,
      .failDownload,
      track: 'video',
      bytes: [1, 2],
      headers: {
        'content-length': ['4'],
        'etag': ['W/"a"'],
      },
    );
    final request = await run(
      206,
      .completed,
      track: 'video',
      bytes: [3, 4],
      headers: {
        'content-range': ['bytes 2-3/4'],
      },
    );
    expect(request.headers.containsKey('if-range'), isFalse);
    expect(file.readAsBytesSync(), [1, 2, 3, 4]);
  });

  test('200 carrying a partial Content-Range cannot replace a file', () async {
    await run(
      200,
      .failDownload,
      bytes: [3, 4],
      headers: {
        'content-range': ['bytes 2-3/4'],
      },
    );
    expect(file.readAsBytesSync(), [1, 2]);
  });

  for (final code in [206, 416]) {
    test('$code checks local size again after the request', () async {
      await run(
        code,
        .failDownload,
        bytes: [3, 4],
        headers: {
          'content-range': [code == 206 ? 'bytes 2-3/4' : 'bytes */2'],
        },
        beforeResponse: () => file.writeAsBytesSync([9]),
      );
      expect(file.readAsBytesSync(), [9]);
    });
  }

  for (final encoding in ['br', 'gzip']) {
    for (final status in [200, 206]) {
      test(
        '$encoding $status is rejected without touching the partial',
        () async {
          await run(
            status,
            .failDownload,
            bytes: [7, 8],
            headers: {
              'content-encoding': [encoding],
              if (status == 206) 'content-range': ['bytes 2-3/4'],
            },
          );
          expect(file.readAsBytesSync(), [1, 2]);
        },
      );
    }
  }
  test('early 416, duplicate range and 503 release stalled adapter once without retry', () async {
    await run(
      416,
      .completed,
      headers: {
        'content-range': ['bytes */2'],
      },
    );
    await run(
      206,
      .failDownload,
      headers: {
        'content-range': ['bytes 2-3/4', 'bytes 2-3/4'],
      },
    );
    await run(503, .failDownload);
    expect(file.readAsBytesSync(), [1, 2]);
  });
  for (final (original, changed) in [
    ('80/avc', '80/hevc'),
    ('audio/1', 'audio/2'),
  ]) {
    test(
      'changed $original to $changed requires full replacement; failed replacement keeps identity',
      () async {
        final first = await run(
          200,
          .completed,
          track: original,
          bytes: [3, 4, 5, 6],
          headers: {
            'etag': ['"a"'],
            'content-length': ['4'],
          },
        );
        file.writeAsBytesSync([3, 4]);
        expect(first.headers.containsKey('range'), isFalse);
        for (final code in [206, 416, 200]) {
          final bad = await run(
            code,
            .failDownload,
            track: changed,
            bytes: code == 200 ? [5] : [5, 6],
            headers: {
              'content-range': [code == 416 ? 'bytes */2' : 'bytes 2-3/4'],
            },
          );
          expect(bad.headers.containsKey('range'), isFalse);
          expect(file.readAsBytesSync(), [3, 4]);
        }
        final old = await run(
          206,
          .failDownload,
          track: original,
          headers: {
            'etag': ['"b"'],
            'content-range': ['bytes 2-3/4'],
          },
        );
        expect(old.headers['if-range'], '"a"');
        expect(old.headers['range'], 'bytes=2-');
        await run(
          206,
          .completed,
          track: original,
          headers: {
            'etag': ['"a"'],
            'content-range': ['bytes 2-3/4'],
          },
          bytes: [5, 6],
        );
        expect(file.readAsBytesSync(), [3, 4, 5, 6]);
        await run(200, .completed, track: changed, bytes: [7, 8]);
        expect(file.readAsBytesSync(), [7, 8]);
      },
    );
  }
}
