import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_area_list/area_item.dart';
import 'package:PiliPlus/models_new/live/live_area_list/area_list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:flutter/scheduler.dart' show TickerProvider;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' show TabController;

/// F1-16：重试/刷新会第二次进响应处理，不能无条件重建 TabController。
///
/// 同长时复用旧实例（视图无感）；长度变了才重建，且旧的先 dispose（否则
/// 泄漏 ticker）。重建路径要求多 ticker 的 provider（控制器侧换用
/// GetTickerProviderStateMixin）：单 ticker 的 GetSingleTickerProviderStateMixin
/// 建过一个 ticker 后 `_ticker` 永不复位，dispose 旧的再建新的也会撞 debug assert。
TabController ensureTabController(
  TabController? current,
  int length, {
  int? initialIndex,
  required TickerProvider vsync,
}) {
  if (current != null) {
    if (current.length == length &&
        (initialIndex == null || current.index == initialIndex)) {
      return current; // 复用：同一份列表重试/刷新，不重建。
    }
    current.dispose();
  }
  return TabController(
    length: length,
    initialIndex: initialIndex ?? 0,
    vsync: vsync,
  );
}

class LiveAreaController extends CommonListController<List<AreaList>?, AreaList>
    // F1-16：重建路径（长度变化时 dispose 旧的再建）要多 ticker 的 provider；
    // 单 ticker 的 GetSingleTickerProviderStateMixin 建过一个 ticker 后
    // `_ticker` 永不复位，即便先 dispose 也会撞 debug assert。
    with GetTickerProviderStateMixin {
  late final isLogin = Accounts.main.isLogin;

  late final isEditing = false.obs;
  late final favInfo = {};

  TabController? tabController;

  @override
  void onInit() {
    super.onInit();
    if (isLogin) {
      queryFavTags();
    }
    queryData();
  }

  @override
  Future<void> onRefresh() {
    if (isLogin) {
      queryFavTags();
    }
    return super.onRefresh();
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<List<AreaList>?> response) {
    final length = response.response?.length;
    if (length != null && length != 0) {
      // F1-16：重试/刷新第二次进来时复用或先 dispose 再建，不再无条件重建。
      tabController = ensureTabController(tabController, length, vsync: this);
    }
    return super.customHandleResponse(isRefresh, response);
  }

  Rx<LoadingState<List<AreaItem>>> favState =
      LoadingState<List<AreaItem>>.loading().obs;

  @override
  Future<LoadingState<List<AreaList>?>> customGetData() =>
      LiveHttp.liveAreaList();

  Future<void> queryFavTags() async {
    favState.value = await LiveHttp.getLiveFavTag();
  }

  Future<void> setFavTag() async {
    if (favState.value case Success(:final response)) {
      final res = await LiveHttp.setLiveFavTag(
        ids: response.map((e) => e.id).join(','),
      );
      if (res.isSuccess) {
        isEditing.toggle();
        SmartDialog.showToast('设置成功');
      } else {
        res.toast();
      }
    } else {
      isEditing.toggle();
    }
  }

  void onEdit() {
    if (isEditing.value) {
      setFavTag();
    } else {
      isEditing.toggle();
    }
  }

  @override
  void onClose() {
    tabController?.dispose();
    tabController = null;
    super.onClose();
  }
}
