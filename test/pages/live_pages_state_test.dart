// F1-16 + F1-17：live 三个页面 controller 第二次成功响应不得无条件重建 TabController；
// live_dm_block 删除必须按身份定位 + 在飞闸。
//
// 旧行为：每次成功响应都 `tabController = TabController(...)`：
//   - `live_area`/`live_area_detail` 还有 `assert(tabController == null)`，重试
//     就炸 debug assert；
//   - 即使去掉 assert，单 ticker 的 GetSingleTickerProviderStateMixin 建过一个
//     ticker 后 `_ticker` 永不复位，第二次创建照样抛 FlutterError；release 下
//     则泄漏旧 ticker。
// 修复：`ensureTabController` —— 同长（detail 还要求同初始 index）时复用旧实例，
// 长度变了才先 dispose 旧的再建；mixin 换多 ticker 的 GetTickerProviderStateMixin。
//
// 判别力：直接驱动**生产** controller（fake 数据源），真实跑两次成功响应。
// 回退成无条件重建 ⇒ 第二次 `TabController(vsync: this)` 在 debug 下必炸
// FlutterError，用例红。

import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_area_list/area_item.dart';
import 'package:PiliPlus/models_new/live/live_emote/datum.dart'
    show LiveEmoteDatum;
import 'package:PiliPlus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:PiliPlus/pages/live_area/controller.dart' show ensureTabController;
import 'package:PiliPlus/pages/live_area_detail/controller.dart';
import 'package:PiliPlus/pages/live_dm_block/controller.dart';
import 'package:PiliPlus/pages/live_emote/controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Vs extends GetxController with GetTickerProviderStateMixin {}

class _FakeAreaDetail extends LiveAreaDetailController {
  _FakeAreaDetail() : super(1, 1);

  int calls = 0;
  List<AreaItem>? next;

  @override
  Future<LoadingState<List<AreaItem>?>> customGetData() async {
    calls++;
    return Success<List<AreaItem>?>(next);
  }
}

class _FakeEmote extends LiveEmotePanelController {
  _FakeEmote() : super(1);

  List<LiveEmoteDatum>? next;

  @override
  Future<LoadingState<List<LiveEmoteDatum>?>> customGetData() async =>
      Success<List<LiveEmoteDatum>?>(next);
}

/// 旧的 controller 必须已 dispose：dispose 后再用会抛 StateError（ChangeNotifier 来自 listen 包）。
const Matcher alreadyDisposed = throwsStateError;

void main() {
  setUp(() {
    Get.testMode = true;
  });

  test('ensureTabController：同长复用，长度变化先 dispose 再建', () {
    final vs = _Vs();
    final first = ensureTabController(null, 3, vsync: vs);
    expect(first.length, 3);

    // 同长重试/刷新：必须复用（identity 不变），而不是拆了重建。
    expect(
      identical(first, ensureTabController(first, 3, vsync: vs)),
      isTrue,
      reason: '同一份列表的重试不该重建 TabController',
    );

    // 长度变化：旧的先 dispose（二次 dispose 抛错证明），新的 identity 不同。
    final second = ensureTabController(first, 5, vsync: vs);
    expect(identical(first, second), isFalse);
    expect(second.length, 5);
    expect(() => first.addListener(() {}), alreadyDisposed,
        reason: '旧实例必须已 dispose（disposed 后 addListener 抛 StateError）');
    second.dispose();
  });

  test('ensureTabController：detail 场景 initialIndex 变了也要重建', () {
    final vs = _Vs();
    final first = ensureTabController(null, 3, initialIndex: 0, vsync: vs);
    final second = ensureTabController(
      first,
      3,
      initialIndex: 2,
      vsync: vs,
    );
    expect(identical(first, second), isFalse);
    expect(second.index, 2);
    expect(() => first.addListener(() {}), alreadyDisposed,
        reason: '旧实例必须已 dispose（disposed 后 addListener 抛 StateError）');
    second.dispose();
  });

  test('live_area_detail：连续两次同长成功响应不炸 assert，复用同一实例', () async {
    final c = _FakeAreaDetail()
      ..next = [
        const AreaItem(id: 1, name: 'a'),
        const AreaItem(id: 2, name: 'b'),
      ];
    await c.queryData();
    final first = c.tabController!;
    expect(first.length, 2);

    await c.queryData(); // 重试：第二次成功响应
    expect(identical(c.tabController, first), isTrue, reason: '同长必须复用');
    expect(c.tabController!.length, 2);
  });

  test('live_area_detail：长度变化的重试会 dispose 旧的并换新实例', () async {
    final c = _FakeAreaDetail()
      ..next = [
        const AreaItem(id: 1, name: 'a'),
        const AreaItem(id: 2, name: 'b'),
      ];
    await c.queryData();
    final first = c.tabController!;
    expect(first.length, 2);

    c.next = [
      const AreaItem(id: 1, name: 'a'),
      const AreaItem(id: 2, name: 'b'),
      const AreaItem(id: 3, name: 'c'),
    ];
    await c.queryData();
    final second = c.tabController!;
    expect(identical(first, second), isFalse);
    expect(second.length, 3);
    expect(() => first.addListener(() {}), alreadyDisposed,
        reason: '旧实例必须已 dispose（disposed 后 addListener 抛 StateError）');
  });

  test('live_emote：连续两次成功响应不炸 assert，同长复用', () async {
    final c = _FakeEmote()
      ..next = List<LiveEmoteDatum>.generate(
        2,
        (_) => LiveEmoteDatum(pkgType: 0),
      );
    await c.queryData();
    final first = c.tabController!;
    expect(first.length, 2);

    await c.queryData();
    expect(identical(c.tabController, first), isTrue);
  });

  // 源码契约：三个文件的响应处理里不许再出现无条件重建与 debug assert。
  test('三个 live controller 源码契约：无 assert(tabController == null)，走 ensureTabController', () {
    for (final path in <String>[
      'lib/pages/live_area/controller.dart',
      'lib/pages/live_area_detail/controller.dart',
      'lib/pages/live_emote/controller.dart',
    ]) {
      final text = File(path).readAsStringSync();
      expect(text.contains('assert(tabController == null)'), isFalse,
          reason: '$path 不许再保留二次响应必炸的 debug assert');
      expect(text, contains('ensureTabController('),
          reason: '$path 必须走复用/dispose-再建 的统一入口');
      expect(RegExp(r'with\s+GetSingleTickerProviderStateMixin').hasMatch(text),
          isFalse,
          reason: '$path 的重建路径需要多 ticker provider（单 ticker mixin 二次创建必炸）');
    }
  });

  dmBlockTests();
}

// F1-17：直播间屏蔽列表的删除必须按 uid/keyword 身份定位 + in-flight 闸。
//
// 旧行为：`shieldUserList.removeAt(index)` / `keywordList.removeAt(index)`——
// 弱网下请求在飞时列表被外部重排（例如 insert(0) 的新增、另一行删完位移），
// 旧下标删错行甚至 RangeError；同一行双击还会发两份请求。
// 修复：`onRemove` 内部用 indexWhere/indexOf 按 uid/keyword 定位，找不到 no-op；
// `_removing` 按 `u:<uid>`/`k:<keyword>` 做在飞闸，双击只算一次。
//
// 判别力：把 onRemove 改回 `removeAt(index)` 或去掉在飞闸，下面的用例都会红。
void dmBlockTests() {
  setUp(() {
    Get.testMode = true;
    Get.parameters = {'roomId': 'test-room'};
  });

  LiveDmBlockController controller() => LiveDmBlockController();

  test('双击同一行（两次 onRemove 都在飞）：只发一次请求，列表长度只减 1', () async {
    final c = controller();
    c.shieldUserList.addAll([
      ShieldUserList(uid: 1, uname: 'a'),
      ShieldUserList(uid: 2, uname: 'b'),
    ]);
    final calls = <Object>[];
    c.removeRemote = (item) async {
      calls.add(item);
      // 第一次请求还没回来时，第二次点击就到了：这里不 await 第一个 future。
      return true;
    };

    final f1 = c.onRemove(0, c.shieldUserList[0]);
    final f2 = c.onRemove(1, c.shieldUserList[0]); // 双击：同一 uid，下标已错位
    await Future.wait([f1, f2]);

    expect(calls, hasLength(1), reason: '同一行在飞时双击只允许发一份请求');
    expect(c.shieldUserList.map((e) => e.uid), [2], reason: '只删命中身份的那一条');
  });

  test('在飞结束后同一行可以再次删除（闸门必须在 finally 释放）', () async {
    final c = controller();
    c.keywordList.addAll(['x', 'y']);
    var calls = 0;
    c.removeRemote = (_) async {
      calls++;
      return true;
    };

    final f1 = c.onRemove(0, 'x');
    final f2 = c.onRemove(1, 'x'); // 在飞：被闸吞掉
    await Future.wait([f1, f2]);
    expect(calls, 1);
    expect(c.keywordList, ['y']);

    final f3 = c.onRemove(0, 'y'); // 上一轮已结束：必须能正常再删
    await f3;
    expect(calls, 2);
    expect(c.keywordList, isEmpty);
  });

  test('列表被外部重排后，按 uid 身份定位，不删错行、不越界', () async {
    final c = controller();
    c.shieldUserList.addAll([
      ShieldUserList(uid: 1, uname: 'a'),
      ShieldUserList(uid: 2, uname: 'b'),
      ShieldUserList(uid: 3, uname: 'c'),
    ]);
    c.removeRemote = (_) async => true;

    // 用户点的是 uid=3（当时下标 2）；请求期间列表被外部重排。
    final f = c.onRemove(2, c.shieldUserList[2]);
    c.shieldUserList.insert(0, ShieldUserList(uid: 9, uname: 'new'));
    await f;

    expect(c.shieldUserList.map((e) => e.uid), [9, 1, 2],
        reason: '删的必须是 uid=3，而不是旧下标指向的行');
  });

  test('关键词按内容定位：身份已不在列表里时 no-op，不越界不删错', () async {
    final c = controller();
    c.keywordList.addAll(['x', 'y']);
    c.removeRemote = (_) async => true;

    final f = c.onRemove(0, 'x');
    c.keywordList.clear(); // 服务端/别处已经把列表清了
    c.keywordList.addAll(['y']);
    await f;

    expect(c.keywordList, ['y'], reason: '找不到身份就 no-op，不许删错行');
  });

  test('删除请求失败：列表不动，闸门照常释放', () async {
    final c = controller();
    c.keywordList.addAll(['x', 'y']);
    c.removeRemote = (_) async => false;

    await c.onRemove(0, 'x');
    expect(c.keywordList, ['x', 'y'], reason: '失败不删本地');

    c.removeRemote = (_) async => true;
    await c.onRemove(0, 'x');
    expect(c.keywordList, ['y'], reason: '失败释放闸门后仍可重试删除');
  });

  // 源码契约：不许再按点击下标 removeAt，闸门不许丢。
  test('onRemove 源码契约：身份定位（indexWhere/indexOf）+ _removing 闸', () {
    final text = File('lib/pages/live_dm_block/controller.dart').readAsStringSync();
    final i = text.indexOf('Future<void> onRemove(');
    expect(i, greaterThanOrEqualTo(0));
    final closeIndex = text.indexOf('void onClose()');
    final block = text.substring(i, closeIndex == -1 ? text.length : closeIndex);
    expect(block, contains('indexWhere'), reason: '屏蔽用户必须按 uid 身份定位');
    expect(block, contains('indexOf'), reason: '关键词必须按内容定位');
    expect(block, contains('_removing.add'), reason: '必须有在飞闸');
    expect(block, contains('finally'), reason: '闸门必须在 finally 释放');
    expect(
      block.contains('shieldUserList.removeAt(index)'),
      isFalse,
      reason: '不许回退成按点击下标删除',
    );
    expect(
      block.contains('keywordList.removeAt(index)'),
      isFalse,
      reason: '不许回退成按点击下标删除',
    );
  });
}
