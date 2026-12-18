import 'dart:math';

import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/live/live_area_list/area_item.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/live_area/controller.dart' show ensureTabController;
import 'package:get/get_state_manager/src/rx_flutter/rx_ticket_provider_mixin.dart'
    show GetTickerProviderStateMixin;
import 'package:material_ui/material_ui.dart' show TabController;

class LiveAreaDetailController
    extends CommonListController<List<AreaItem>?, AreaItem>
    // F1-16：重建路径（长度变化时 dispose 旧的再建）要多 ticker 的 provider。
    with GetTickerProviderStateMixin {
  LiveAreaDetailController(this.areaId, this.parentAreaId);
  final dynamic areaId;
  final dynamic parentAreaId;

  TabController? tabController;

  bool showFirstFrame = false;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<AreaItem>? getDataList(List<AreaItem>? response) {
    if (response != null && response.isNotEmpty) {
      final initialIndex = max(0, response.indexWhere((e) => e.id == areaId));
      // F1-16：重试/刷新第二次进来时复用或先 dispose 再建，不再无条件重建。
      tabController = ensureTabController(
        tabController,
        response.length,
        initialIndex: initialIndex,
        vsync: this,
      );
    }
    return response;
  }

  @override
  Future<LoadingState<List<AreaItem>?>> customGetData() =>
      LiveHttp.liveRoomAreaList(parentid: parentAreaId);

  @override
  void onClose() {
    tabController?.dispose();
    tabController = null;
    super.onClose();
  }
}
