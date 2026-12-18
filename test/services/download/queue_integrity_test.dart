// 下载队列完整性（B2-11）：
// - `initDownloadList()` 重建列表前必须清空 `waitDownloadQueue`，否则每改一次
//   下载目录，未完成条目就在队列里多出一份（完成时按 cid 去重也随之失效）；
// - `_completeDownload` 入列表前按 cid 去重，同一视频不得在库里出现两次；
// - `_createDownload` 只在「当前没有条目」时抢占队列，与 Batch5 `deletePage`
//   的语义一致（当前条目是 pause 时也不得静默恢复队列）。

import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 只接管「开始下一条」这一步：真实实现会去取弹幕 / 播放地址（要联网）。
class _QueueService extends DownloadService {
  final started = <int>[];

  @override
  Future<void> queueDownload(BiliDownloadEntryInfo entry) async {
    started.add(entry.cid);
  }
}

BiliDownloadEntryInfo entry(
  int cid, {
  required String dir,
  bool isCompleted = false,
}) =>
    BiliDownloadEntryInfo(
        isCompleted: isCompleted,
        totalBytes: 100,
        downloadedBytes: isCompleted ? 100 : 40,
        title: 'p$cid',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 100,
        totalTimeMilli: 1000,
        danmakuCount: 0,
        avid: cid,
        bvid: 'BV1',
        pageData: PageInfo(cid: cid, page: cid, hasAlias: false, tid: 0),
      )
      ..pageDirPath = dir
      ..entryDirPath = '$dir/c_$cid';

/// 按 `_readDownloadDirectory` 的期望布局落盘一条 entry.json。
File writeEntryJson(String pageDir, BiliDownloadEntryInfo e) =>
    File(
        '${e.entryDirPath}/entry.json',
      )
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(e.toJson()));

/// `initDownloadList()` + 等它读完（设置里改下载目录就是这么调用的）。
Future<void> reload(DownloadService service) async {
  service.initDownloadList();
  await service.waitForInitialization;
}

void main() {
  late Directory tmp;

  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('download_hive_');
    Hive.init(hiveDir.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  tearDownAll(() async {
    await Hive.close();
    if (hiveDir.existsSync()) {
      hiveDir.deleteSync(recursive: true);
    }
  });

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('queue_integrity_');
    // `downloadPath` 是 path_utils 的全局变量（图上由 main 的启动步骤赋值）。
    downloadPath = tmp.path;
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  group('_readDownloadList 重建（B2-11）', () {
    test('连续两次 initDownloadList：队列仍是 2 条，不翻倍', () async {
      final pageDir = '${tmp.path}/100';
      writeEntryJson(pageDir, entry(1, dir: pageDir));
      writeEntryJson(pageDir, entry(2, dir: pageDir));

      final service = _QueueService();
      await reload(service);
      expect(service.waitDownloadQueue.map((e) => e.cid).toSet(), {1, 2});

      // 设置里改 / 重置下载目录会再调一次 initDownloadList。
      await reload(service);

      expect(
        service.waitDownloadQueue.map((e) => e.cid).toList(),
        hasLength(2),
        reason: '重建前必须清空 waitDownloadQueue，否则每条未完成条目多一份',
      );
      expect(service.downloadList, isEmpty);
    });

    test('已完成条目只进 downloadList，不进队列', () async {
      final pageDir = '${tmp.path}/100';
      writeEntryJson(pageDir, entry(3, dir: pageDir, isCompleted: true));

      final service = _QueueService();
      await reload(service);

      expect(service.downloadList.map((e) => e.cid), [3]);
      expect(service.waitDownloadQueue, isEmpty);
    });
  });

  group('_completeDownload 入列表去重（B2-11）', () {
    test('同一 cid 已在列表里：完成后只留一条', () async {
      final pageDir = '${tmp.path}/100';
      final done = entry(1, dir: pageDir, isCompleted: true);
      writeEntryJson(pageDir, done);

      // 旧列表里已经有一条同 cid（例如上一次重建留下的副本）。
      final service = _QueueService()
        ..downloadList.add(entry(1, dir: pageDir))
        ..curDownload.value = entry(1, dir: pageDir)
        ..curDownload.value!.status = DownloadStatus.downloading;

      await service.completeDownloadForTest();

      expect(
        service.downloadList.where((e) => e.cid == 1).length,
        1,
        reason: 'insert 前必须先 removeWhere(cid ==)，否则同一视频进库两次',
      );
      expect(service.downloadList.first.cid, 1);
      expect(service.waitDownloadQueue, isEmpty);
    });
  });

  group('_createDownload 抢占守卫（对齐 deletePage 语义）', () {
    test('当前条目为 pause：新建下载不得抢队列', () async {
      final service = _QueueService();
      service.curDownload.value = entry(1, dir: '${tmp.path}/100')
        ..status = DownloadStatus.pause;

      await service.createDownloadForTest(entry(2, dir: '${tmp.path}/200'));

      expect(
        service.started,
        isEmpty,
        reason: '用户暂停的队列不得被新建下载静默恢复',
      );
      // 新条目仍然要进队列 + 落盘，等用户自己恢复。
      expect(service.waitDownloadQueue.map((e) => e.cid), [2]);
      expect(
        File('${tmp.path}/2/c_2/entry.json').existsSync(),
        isTrue,
        reason: '新建下载必须先把 entry.json 落盘',
      );
    });

    test('当前条目在飞：新建下载不抢（回归）', () async {
      final service = _QueueService();
      service.curDownload.value = entry(1, dir: '${tmp.path}/100')
        ..status = DownloadStatus.downloading;

      await service.createDownloadForTest(entry(2, dir: '${tmp.path}/200'));

      expect(service.started, isEmpty);
      expect(service.waitDownloadQueue.map((e) => e.cid), [2]);
    });

    test('阳性对照：当前没有条目 → 立刻开始下', () async {
      final service = _QueueService();

      await service.createDownloadForTest(entry(2, dir: '${tmp.path}/200'));

      expect(service.started, [2]);
      expect(service.waitDownloadQueue.map((e) => e.cid), [2]);
    });
  });
}
