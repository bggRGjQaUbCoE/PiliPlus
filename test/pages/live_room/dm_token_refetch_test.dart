import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_dm_info/data.dart';
import 'package:PiliPlus/models_new/live/live_dm_info/host_list.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

/// P2-1（B1-02 页面侧）：弹幕 token 失效后只清 `dmInfo`/`_msgStream`，
/// toast 却说「正在重新获取弹幕凭证」——认证失败不改变播放器状态，而
/// `startLiveMsgStream` 的调用点全在播放态翻转/生命周期/二级页返回，
/// 所以观看中 token 失效会一直静默到下次切后台。
///
/// 这里驱动**生产**的 [LiveRoomController]：真实构造 + 真实的
/// `initDm` 接线（`stream.onAuthFailed` 就是页面侧回调），只把「拉 token」
/// 和「toast」两个出口换成 fake，断言：
/// 1. 认证失败 ⇒ 恰好再取一次 token（`liveRoomGetDanmakuToken` 调用 +1）；
/// 2. 新 token 真的替换掉 `dmInfo`，新连接用新 token；
/// 3. 重取到的 token 再被拒 ⇒ 不再循环（总取数 ≤2），并给出与行为一致的提示；
/// 4. 旧流的迟到失败（代际已被替换/清空）不得触发第二次重取。
void main() {
  late Directory tempDir;

  setUpAll(() async {
    // 控制器字段初始化读 Pref（设置箱），不需要 libmpv。
    tempDir = await Directory.systemTemp.createTemp('piliplus-dm-refetch-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    Get.testMode = true;
  });

  tearDownAll(() async {
    await Hive.close();
    await Directory(tempDir.path).delete(recursive: true);
  });

  setUp(() {
    Get.routing.update((routing) => routing.args = 12345);
  });

  LiveDmInfoData info(String token) => LiveDmInfoData(
    token: token,
    // 立刻拒绝连接的本机端口：initDm 只负责建流，握手失败走重连，
    // 不会触网到外网/不依赖 libmpv。
    hostList: [HostList(host: '127.0.0.1', wssPort: 1)],
  );

  test('认证失败 → 恰好重取一次 token，dmInfo 与新流都换成新 token', () async {
    final controller = LiveRoomController('dm-refetch');
    addTearDown(controller.stopLiveMsgStream);

    var fetches = 0;
    controller.dmTokenFetcher = ({required Object roomId}) async {
      fetches++;
      return Success(info('token-$fetches'));
    };
    final toasts = <String>[];
    controller.dmToast = toasts.add;

    // 生产路径：startLiveMsgStream 首次取 token → initDm → 真实 onAuthFailed 接线
    controller.messages.add('existing'); // 跳过 prefetchDM 的预取请求
    controller.startLiveMsgStream();
    await pumpEventQueue();

    expect(fetches, 1, reason: '首次进入必须取一次 token');
    expect(controller.dmInfo?.token, 'token-1');
    final first = controller.msgStream!;
    expect(first.streamToken, 'token-1');

    first.onAuthFailed!(-111);
    await pumpEventQueue();

    expect(fetches, 2, reason: 'token 被拒后必须主动重取一次，而不是只清状态');
    expect(controller.dmInfo?.token, 'token-2', reason: '旧凭证必须被新值替换');
    final second = controller.msgStream!;
    expect(identical(second, first), isFalse, reason: '必须是一条新连接');
    expect(second.streamToken, 'token-2', reason: '新流必须用新 token');
    expect(toasts.last, contains('正在重新获取'));

    first.close();
    second.close();
  });

  test('重取到的 token 再被拒 ⇒ 不无限重试（总取数 ≤2）且提示与行为一致', () async {
    final controller = LiveRoomController('dm-refetch-cap');
    addTearDown(controller.stopLiveMsgStream);

    var fetches = 0;
    controller.dmTokenFetcher = ({required Object roomId}) async {
      fetches++;
      return Success(info('token-$fetches'));
    };
    final toasts = <String>[];
    controller.dmToast = toasts.add;

    controller.messages.add('existing');
    controller.startLiveMsgStream();
    await pumpEventQueue();

    final first = controller.msgStream!;
    first.onAuthFailed!(-111);
    await pumpEventQueue();
    final second = controller.msgStream!;
    expect(fetches, 2);

    // 第二条也认证失败：预算已用完，不能再取第三次
    second.onAuthFailed!(-111);
    await pumpEventQueue();
    expect(fetches, 2, reason: '重取一次仍失败必须停手（≤2 次调用），否则是重取风暴');
    expect(controller.msgStream, isNull);
    expect(controller.dmInfo, isNull);
    expect(toasts.last, contains('重新进入直播间'), reason: '文案必须说明重取失败，而不是「正在重新获取」');

    // 旧流的迟到失败：代际已被清空/替换，不得再触发重取（_msgStream == null 去重）
    first.onAuthFailed!(-111);
    first.onAuthFailed!(-111);
    await pumpEventQueue();
    expect(fetches, 2, reason: '过期流的回调必须 no-op，不能刷取 token / 刷 toast');
    expect(
      toasts.where((t) => t.contains('正在重新获取')).length,
      1,
      reason: '「正在重新获取」只该在真的发起重取时出现一次',
    );

    first.close();
    second.close();
  });

  test('停流（退房）后旧流的认证失败不再重取', () async {
    final controller = LiveRoomController('dm-refetch-closed');
    var fetches = 0;
    controller
      ..dmTokenFetcher = (({required Object roomId}) async {
        fetches++;
        return Success(info('token-$fetches'));
      })
      ..dmToast = (_) {}
      ..messages.add('existing')
      ..startLiveMsgStream();
    await pumpEventQueue();
    final stream = controller.msgStream!;

    controller.stopLiveMsgStream();
    stream.onAuthFailed!(-111);
    await pumpEventQueue();

    expect(fetches, 1, reason: '已退房/已停流时不得再拉 token');
    stream.close();
  });

  test('重取时网络异常 ⇒ 不抛给 zone，提示与行为一致', () async {
    final controller = LiveRoomController('dm-refetch-error');
    addTearDown(controller.stopLiveMsgStream);

    var fetches = 0;
    controller.dmTokenFetcher = ({required Object roomId}) async {
      fetches++;
      if (fetches == 1) return Success(info('token-1'));
      throw StateError('network down');
    };
    final toasts = <String>[];
    controller.dmToast = toasts.add;

    controller.messages.add('existing');
    controller.startLiveMsgStream();
    await pumpEventQueue();

    final stream = controller.msgStream!;
    stream.onAuthFailed!(-111);
    await pumpEventQueue();

    expect(fetches, 2);
    expect(controller.msgStream, isNull);
    expect(controller.dmInfo, isNull);
    expect(toasts.last, contains('重新进入直播间'));
    stream.close();
  });
}
