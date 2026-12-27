import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late File file;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('pili-download-');
    file = await File('${root.path}/partial').writeAsBytes([1, 2]);
    downloadPath = root.path;
  });
  tearDown(() => root.delete(recursive: true));

  Future<DownloadStatus> run(
    int code,
    List<int> bytes, {
    String? range,
    int? length,
    bool cancelOnStart = false,
  }) async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.headers['range'], 'bytes=2-');
          final headers = <String, List<String>>{
            'content-length': ['${length ?? bytes.length}'],
            if (range != null) 'content-range': [range],
          };
          handler.resolve(
            Response<ResponseBody>(
              requestOptions: options,
              statusCode: code,
              headers: Headers.fromMap(headers),
              data: ResponseBody.fromBytes(bytes, code, headers: headers),
            ),
          );
        },
      ),
    );
    var callbacks = 0;
    late final DownloadManager manager;
    manager = DownloadManager(
      client: dio,
      url: 'https://example.invalid/video',
      path: file.path,
      onReceiveProgress: cancelOnStart
          ? (_, _) {
              manager.cancel(isDelete: false);
            }
          : null,
      onDone: ([_]) {
        callbacks++;
      },
    );
    await manager.task;
    expect(callbacks, 1);
    return manager.status;
  }

  test(
    'empty or oversized first response cannot truncate existing data',
    () async {
      expect(await run(200, []), DownloadStatus.failDownload);
      expect(await run(200, [], length: 3), DownloadStatus.failDownload);
      expect(await run(200, [4, 5], length: 1), DownloadStatus.failDownload);
      expect(await file.readAsBytes(), [1, 2]);
    },
  );
  test('200 replaces rather than appends', () async {
    expect(await run(200, [1, 2, 3]), DownloadStatus.completed);
    expect(await file.readAsBytes(), [1, 2, 3]);
  });
  test('206 resumes from the exact byte', () async {
    expect(
      await run(206, [3, 4], range: 'bytes 2-3/4'),
      DownloadStatus.completed,
    );
    expect(await file.readAsBytes(), [1, 2, 3, 4]);
  });
  test(
    'wrong offset, transient failure and invalid 416 preserve partial data',
    () async {
      expect(
        await run(206, [4], range: 'bytes 3-3/4'),
        DownloadStatus.failDownload,
      );
      expect(
        await run(416, [9], range: 'bytes */5'),
        DownloadStatus.failDownload,
      );
      expect(await run(416, [9], range: 'bytes */2'), DownloadStatus.completed);
      expect(await file.readAsBytes(), [1, 2]);
    },
  );
  test('conflicting length headers never append to the partial file', () async {
    expect(
      await run(206, [3, 4], range: 'bytes 2-3/4', length: 1),
      DownloadStatus.failDownload,
    );
    expect(await file.readAsBytes(), [1, 2]);
  });
  test(
    'pause before writing a full response preserves the partial file',
    () async {
      expect(await run(200, [3, 4], cancelOnStart: true), DownloadStatus.pause);
      expect(await file.readAsBytes(), [1, 2]);
    },
  );
  test('truncated body cannot complete', () async {
    expect(
      await run(206, [3], range: 'bytes 2-3/4', length: 2),
      DownloadStatus.failDownload,
    );
  });
  Future<void> writeEntry(String dir, int cid) async {
    final entry = BiliDownloadEntryInfo(
      isCompleted: false,
      totalBytes: 4,
      downloadedBytes: 2,
      title: 'test',
      cover: '',
      preferedVideoQuality: 80,
      guessedTotalBytes: 4,
      totalTimeMilli: 1000,
      danmakuCount: 0,
      avid: 1,
      bvid: '',
      source: SourceInfo(avId: 1, cid: cid),
    );
    final target = File('$dir/1/$cid/entry.json');
    await target.create(recursive: true);
    await target.writeAsString(jsonEncode(entry.toJson()));
  }

  test('rescan replaces queues, keeps active identity and does not restart downloads', () async {
    await writeEntry(root.path, 1);
    final other = await root.createTemp('other-');
    await writeEntry(other.path, 2);
    final service = DownloadService()..initDownloadList();
    await service.waitForCurrentScan();
    final first = service.waitDownloadQueue.single;
    expect(service.curDownload.value, isNull);
    service.curDownload.value = first;
    service.initDownloadList();
    await service.waitForCurrentScan();
    expect(service.waitDownloadQueue.single, same(first));
    service.initDownloadList();
    final old = service.waitForInitialization;
    downloadPath = other.path;
    service.initDownloadList();
    await Future.wait([old, service.waitForCurrentScan()]);
    expect(service.waitDownloadQueue.single.cid, 2);
    expect(service.curDownload.value, isNull);
  });
}
