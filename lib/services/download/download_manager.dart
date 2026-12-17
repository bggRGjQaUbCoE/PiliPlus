import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/resume_policy.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

class DownloadManager {
  final String url;
  final String path;
  final void Function(int, int)? onReceiveProgress;
  final void Function([Object? error]) onDone;

  DownloadStatus _status = DownloadStatus.downloading;

  DownloadStatus get status => _status;
  final _cancelToken = CancelToken();
  late Future<void> task;

  DownloadManager({
    required this.url,
    required this.path,
    required this.onReceiveProgress,
    required this.onDone,
  }) {
    task = _start();
  }

  Future<void> _start() async {
    int received;

    final file = File(path);
    if (file.existsSync()) {
      received = await file.length();
    } else {
      file.createSync(recursive: true);
      received = 0;
    }

    IOSink sink = file.openWrite(
      mode: received == 0 ? FileMode.writeOnly : FileMode.writeOnlyAppend,
    );

    Future<void> onError(Object e, {bool delete = false}) async {
      try {
        await sink.close();
      } catch (_) {}
      if (_status == DownloadStatus.downloading) {
        _status = DownloadStatus.failDownload;
        if (delete && file.existsSync()) {
          await file.tryDel();
        }
      }
      onDone(e);
    }

    Response<ResponseBody> response;
    try {
      response = await Request.http11Dio.get<ResponseBody>(
        url.http2https,
        options: Options(
          headers: {'range': 'bytes=$received-'},
          responseType: ResponseType.stream,
          validateStatus: (status) =>
              status != null &&
              (status == 416 || (status >= 200 && status < 300)),
        ),
        cancelToken: _cancelToken,
      );
    } on DioException catch (e) {
      await onError(e, delete: true);
      return;
    }
    final data = response.data!;
    // 这些分支不再读取响应体，但仍需安静地把它消费掉以释放连接。
    Future<void> drainBody() async {
      try {
        await data.stream.drain<void>();
      } catch (_) {}
    }

    final decision = decideResume(
      statusCode: response.statusCode ?? 0,
      received: received,
      contentLength: data.contentLength < 0 ? null : data.contentLength,
      contentRange: response.headers.value('content-range'),
    );

    switch (decision) {
      case ResumeDecision.fail:
        await drainBody();
        await onError(
          StateError('unexpected resume response: ${response.statusCode}'),
          delete: true,
        );
        return;
      case ResumeDecision.complete:
        // 416 且本地长度已等于服务端总长：不写流，直接视为完成。
        await drainBody();
        try {
          await sink.close();
        } catch (_) {}
        _status = DownloadStatus.completed;
        onDone();
        return;
      case ResumeDecision.truncateAndWrite:
        // 服务端忽略了 Range（200）：先关掉追加 sink，再以 writeOnly 重开以截断旧数据。
        try {
          await sink.close();
        } catch (_) {}
        sink = file.openWrite(mode: FileMode.writeOnly);
        received = 0;
        break;
      case ResumeDecision.append:
        break;
    }

    final expectedLength = data.contentLength < 0
        ? null
        : received + data.contentLength;

    if (received == 0 && expectedLength != null) {
      onReceiveProgress?.call(0, expectedLength);
    }

    int? last;
    try {
      await for (final chunk in data.stream) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        if (last != now) {
          last = now;
          onReceiveProgress?.call(received, expectedLength ?? received);
        }
      }
      if (expectedLength != null && received != expectedLength) {
        await onError(
          StateError('incomplete download: $received/$expectedLength'),
          delete: true,
        );
        return;
      }
      await sink.close();
      _status = DownloadStatus.completed;
      onDone();
    } catch (e) {
      await onError(e);
      return;
    }
  }

  Future<void> cancel({required bool isDelete}) {
    if (!isDelete && _status == DownloadStatus.downloading) {
      _status = DownloadStatus.pause;
    }
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    return task;
  }
}
