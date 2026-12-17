import 'dart:io';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// `isLive` 是 [PlPlayerController] 共享单例上的可变标志。
///
/// 旧实现里 `getInstance()`（点播页面的写法，默认 `isLive: false`）会顺手
/// 改写该标记，于是「视频页→直播间→返回视频页」后共享实例的直播语义残留
/// 与否取决于调用顺序。这里钉住新规则：只有显式 `isLive: true` 能置真，
/// 复位只有一个出口 [PlPlayerController.resetToVodSource]（直播间 onClose 调它）。
void main() {
  late Directory tempDir;

  setUpAll(() async {
    // 控制器的字段初始化读 Pref（Hive 设置箱），不需要 libmpv / media_kit。
    tempDir = await Directory.systemTemp.createTemp('piliplus-live-flag-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('直播间退出后共享实例回到点播语义', () {
    final player = PlPlayerController.getInstance(isLive: true);
    expect(player.isLive, isTrue);

    // LiveRoomController.onClose 调用的就是这个 API
    player.resetToVodSource();

    expect(player.isLive, isFalse);
  });

  test('点播页面用默认参数取实例，不得改写直播标记', () {
    final live = PlPlayerController.getInstance(isLive: true);
    expect(live.isLive, isTrue);

    // 视频页 controller 的写法：getInstance()（默认 isLive: false）
    final vod = PlPlayerController.getInstance();
    expect(identical(vod, live), isTrue);
    expect(
      vod.isLive,
      isTrue,
      reason: '复位只能由 resetToVodSource 显式触发，取实例不能顺手改标记',
    );
  });

  test('LiveRoomController.onClose 真的调了复位（控制器不可实例化，只钉接线）', () {
    final source = File(
      'lib/pages/live_room/controller.dart',
    ).readAsStringSync();
    final start = source.indexOf('void onClose()');
    expect(start, isNonNegative, reason: '直播页 controller 的 onClose 不见了');
    final end = source.indexOf('super.onClose();', start);
    expect(end, greaterThan(start));
    expect(source.substring(start, end), contains('resetToVodSource()'));
  });
}
