// `entry.json` 的写入与读取健壮性（B2-12）：
// - 写入走 `entry.json.tmp` → flush → rename（原子），串行化所有写者：
//   目标文件要么是上一份完整内容，要么是新的一份，不会出现半截；
// - `_readDownloadDirectory` 解不开 JSON 时不得静默跳过 / 不得 rethrow：
//   坏文件改名成 `entry.json.broken` 并计入 `brokenEntryCount`。

import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

BiliDownloadEntryInfo entry(
  int cid, {
  required String dir,
  bool isCompleted = false,
  int downloadedBytes = 40,
}) =>
    BiliDownloadEntryInfo(
        isCompleted: isCompleted,
        totalBytes: 100,
        downloadedBytes: downloadedBytes,
        title: 'p$cid',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 100,
        totalTimeMilli: 1000,
        danmakuCount: 0,
        avid: 100,
        bvid: 'BV1',
        pageData: PageInfo(cid: cid, page: cid, hasAlias: false, tid: 0),
      )
      ..pageDirPath = dir
      ..entryDirPath = '$dir/c_$cid';

/// `initDownloadList()` + 等它读完（等价于启动 / 改下载目录后的重建）。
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
    tmp = Directory.systemTemp.createTempSync('entry_json_atomic_');
    downloadPath = tmp.path;
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  group('写 entry.json 是原子的', () {
    test('tmp 写入失败时目标文件保持上一份完整内容', () async {
      final pageDir = '${tmp.path}/100';
      final file = File('$pageDir/c_1/entry.json')..createSync(recursive: true);
      final service = DownloadService();
      final e = entry(1, dir: pageDir);

      await service.writeEntryJsonForTest(e);
      expect(jsonDecode(file.readAsStringSync())['downloaded_bytes'], 40);

      // 让临时文件写入必然失败（`.tmp` 路径被目录占住）。
      Directory('${file.path}.tmp').createSync(recursive: true);
      await expectLater(
        service.writeEntryJsonForTest(e..downloadedBytes = 80),
        throwsA(anything),
        reason: 'tmp 写不进去就必须失败，而不是直接截断写目标文件',
      );
      expect(
        jsonDecode(file.readAsStringSync())['downloaded_bytes'],
        40,
        reason: '旧写法直接 writeAsString 会把目标文件截断成新内容（半截风险）',
      );
    });

    test('并发写同一个 entry：最终文件完整可解析，且不留 .tmp', () async {
      final pageDir = '${tmp.path}/100';
      final file = File('$pageDir/c_1/entry.json')..createSync(recursive: true);
      final service = DownloadService();
      final e = entry(1, dir: pageDir);

      await Future.wait([
        for (var i = 0; i < 8; i++)
          service.writeEntryJsonForTest(e..downloadedBytes = i),
      ]);

      final decoded = jsonDecode(file.readAsStringSync());
      expect(decoded['downloaded_bytes'], inInclusiveRange(0, 7));
      expect(decoded['title'], 'p1');
      expect(
        File('${file.path}.tmp').existsSync(),
        isFalse,
        reason: 'tmp 文件必须被 rename 掉，不能残留',
      );
    });
  });

  group('读 entry.json 遇到损坏文件', () {
    test('截断 JSON：改名成 .broken + 计数，且不抛', () async {
      final pageDir = '${tmp.path}/100';
      final file = File('$pageDir/c_1/entry.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"media_type": 1, "is_com');

      final service = DownloadService();
      // 旧实现在这里抛 FormatException（kDebugMode rethrow），页面级
      // `waitForInitialization` 一起炸。
      await reload(service);

      expect(service.brokenEntryCount, 1);
      expect(
        file.existsSync(),
        isFalse,
        reason: '坏文件必须被改名，否则每次启动都要再解一次',
      );
      expect(File('${file.path}.broken').existsSync(), isTrue);
      expect(service.downloadList, isEmpty);
      expect(service.waitDownloadQueue, isEmpty, reason: '不得留下假条目');
    });

    test('坏一条不影响其它条目：好条目照读，坏条目计数', () async {
      final pageDir = '${tmp.path}/100';
      File('$pageDir/c_bad/entry.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('not json at all');
      File('$pageDir/c_2/entry.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode(entry(2, dir: pageDir, isCompleted: true).toJson()),
        );

      final service = DownloadService();
      await reload(service);

      expect(service.brokenEntryCount, 1);
      expect(service.downloadList.map((e) => e.cid), [2]);
    });

    test('阳性对照：正常 entry.json 仍能读出（含数值）', () async {
      final pageDir = '${tmp.path}/100';
      File('$pageDir/c_1/entry.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(entry(1, dir: pageDir).toJson()));

      final service = DownloadService();
      await reload(service);

      expect(service.brokenEntryCount, 0);
      expect(service.waitDownloadQueue.single.cid, 1);
      expect(service.waitDownloadQueue.single.downloadedBytes, 40);
      expect(service.waitDownloadQueue.single.status, DownloadStatus.wait);
    });
  });
}
