import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveDmBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final roomId = Get.parameters['roomId']!;
  LiveRoomController? _controller;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is LiveRoomController) {
      _controller = args;
    }
    tabController = TabController(length: 2, vsync: this);
    queryData();
  }

  late final TabController tabController;

  bool _isLoaded = false;
  final RxList<String> keywordList = <String>[].obs;
  final RxList<ShieldUserList> shieldUserList = <ShieldUserList>[].obs;

  Future<void> queryData() async {
    final res = await LiveHttp.getLiveInfoByUser(roomId);
    if (res case Success(:final response)) {
      _isLoaded = true;
      final shieldInfo = response.shieldInfo;
      if (shieldInfo == null) return;
      if (shieldInfo.keywordList case final list? when list.isNotEmpty) {
        keywordList.addAll(list);
      }
      if (shieldInfo.shieldUserList case final list? when list.isNotEmpty) {
        shieldUserList.addAll(list);
      }
    } else {
      res.toast();
    }
  }

  void _updateLiveRoomRules() {
    if (_isLoaded && _controller != null) {
      _controller!.updateBlockRules(
        keywordList.rawValue,
        shieldUserList.map((e) => e.uid),
      );
    }
    _controller = null;
  }

  Future<void> addShieldKeyword(bool isKeyword, String value) async {
    if (isKeyword) {
      final res = await LiveHttp.addShieldKeyword(keyword: value);
      if (res.isSuccess) {
        keywordList.insert(0, value);
      } else {
        res.toast();
      }
    } else {
      final res = await LiveHttp.liveShieldUser(
        uid: value,
        roomid: roomId,
        type: 1,
      );
      if (res case Success(:final response)) {
        shieldUserList.insert(0, response);
      } else {
        res.toast();
      }
    }
  }

  /// F1-17：删除在飞标记（按 uid/keyword 身份），同一行双击只发一次请求。
  final Set<String> _removing = {};

  /// 单测接缝（F1-17）：替换真实删除请求，返回是否成功；真实实现失败时内部 toast。
  @visibleForTesting
  Future<bool> Function(Object item)? removeRemote;

  Future<bool> _removeRemote(Object item) async {
    if (item is ShieldUserList) {
      final res = await LiveHttp.liveShieldUser(
        uid: item.uid,
        roomid: roomId,
        type: 0,
      );
      if (!res.isSuccess) {
        res.toast();
      }
      return res.isSuccess;
    }
    final res = await LiveHttp.delShieldKeyword(keyword: item as String);
    if (!res.isSuccess) {
      res.toast();
    }
    return res.isSuccess;
  }

  /// [index] 只为不改视图调用点保留：请求在飞期间列表可能被外部重排/再增删，
  /// 旧下标会删错行或越界；定位一律按 uid/keyword 身份（同 Batch9
  /// danmaku_block 的按 id 定位写法）。
  Future<void> onRemove(int index, Object item) async {
    assert(item is ShieldUserList || item is String);
    final key = item is ShieldUserList ? 'u:${item.uid}' : 'k:${item as String}';
    if (!_removing.add(key)) return; // F1-17：同一行已在飞，吞掉重入
    try {
      final ok = await (removeRemote ?? _removeRemote)(item);
      if (!ok) return;
      if (item is ShieldUserList) {
        final i = shieldUserList.indexWhere((e) => e.uid == item.uid);
        if (i != -1) shieldUserList.removeAt(i);
      } else {
        final i = keywordList.indexOf(item as String);
        if (i != -1) keywordList.removeAt(i);
      }
    } finally {
      _removing.remove(key);
    }
  }

  @override
  void onClose() {
    _updateLiveRoomRules();
    tabController.dispose();
    super.onClose();
  }
}
