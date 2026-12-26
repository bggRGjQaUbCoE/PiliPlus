import 'dart:async';

import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/bubble/dyn_list.dart';
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/pages/bubble/controller.dart';
import 'package:PiliPlus/services/bubble_read_service.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:collection/collection.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart'
    hide ListTile, SliverGridDelegateWithMaxCrossAxisExtent;

class BubblePage extends StatefulWidget {
  const BubblePage({super.key, this.categoryId});

  final String? categoryId;

  @override
  State<BubblePage> createState() => _BubblePageState();
}

class _BubblePageState extends State<BubblePage>
    with AutomaticKeepAliveClientMixin {
  late final BubbleController _controller;

  /// 小站页面令牌，用于单次模式在所有小站页退出后清空已读
  late final int _pageToken;

  @override
  void initState() {
    super.initState();
    _pageToken = BubbleReadService.enterPage();
    _controller = Get.put(
      BubbleController(widget.categoryId),
      tag: widget.categoryId ?? 'all',
    );
  }

  @override
  void dispose() {
    BubbleReadService.leavePage(_pageToken);
    super.dispose();
  }

  BubbleController currCtr([int? index]) {
    try {
      index ??= _controller.tabController!.index;
      if (index != 0) {
        return Get.find<BubbleController>(
          tag: _controller.tabs.value![index].id.toString(),
        );
      }
    } catch (_) {}
    return _controller;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    Widget child = refreshIndicator(
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _controller.scrollController,
        slivers: [
          ViewSliverSafeArea.bottom(
            sliver: Obx(() {
              final loadingState = _controller.loadingState.value;
              return ValueListenableBuilder<int>(
                valueListenable: BubbleReadService.revision,
                builder: (_, _, _) => _buildBody(context, loadingState),
              );
            }),
          ),
        ],
      ),
    );
    if (widget.categoryId != null) {
      return child;
    } else {
      child = ScaffoldLayout(
        body: child,
        fab: ViewSafeArea.bottom(
          minRight: kFloatingActionButtonMargin,
          minBottom: kFloatingActionButtonMargin,
          child: Obx(
            () {
              final sortInfo = _controller.sortInfo.value;
              if (sortInfo == null || sortInfo.showSort != true) {
                return const SizedBox.shrink();
              }
              final item = sortInfo.sortItems?.firstWhereOrNull(
                (e) => e.sortType == sortInfo.curSortType,
              );
              if (item != null) {
                return FloatingActionButton.extended(
                  tooltip: '排序',
                  onPressed: () => showDialog(
                    context: context,
                    builder: (context) => SimpleDialog(
                      clipBehavior: .hardEdge,
                      contentPadding: const .symmetric(vertical: 12),
                      children: sortInfo.sortItems!.map(
                        (e) {
                          final isSelected = item.sortType == e.sortType;
                          return ListTile(
                            dense: true,
                            enabled: !isSelected,
                            onTap: () {
                              Get.back();
                              if (!isSelected) {
                                _controller.onSort(e.sortType);
                              }
                            },
                            title: Text(
                              e.text!,
                              style: const TextStyle(fontSize: 14),
                            ),
                            trailing: isSelected
                                ? const Icon(size: 22, Icons.check)
                                : null,
                          );
                        },
                      ).toList(),
                    ),
                  ),
                  icon: const Icon(Icons.sort, size: 20),
                  label: Text(item.text!),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    }
    return SimpleScaffold(
      appBar: AppBar(
        title: Obx(() {
          final tribeName = _controller.tribeName.value;
          if (tribeName == null) {
            return const SizedBox.shrink();
          }
          return Text('$tribeName小站');
        }),
      ),
      body: ViewSafeArea.horizontal(
        child: Obx(() {
          final tabs = _controller.tabs.value;
          if (tabs == null || tabs.isEmpty) {
            return child;
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TabBar(
                isScrollable: true,
                tabAlignment: .start,
                controller: _controller.tabController,
                onTap: (index) {
                  if (!_controller.tabController!.indexIsChanging) {
                    currCtr().scrollController.animToTop();
                  }
                },
                tabs: tabs.map((item) => Tab(text: item.name!)).toList(),
              ),
              Expanded(
                child: tabBarView(
                  controller: _controller.tabController,
                  children: [
                    KeepAliveWrapper(child: child),
                    ...tabs
                        .skip(1)
                        .map((item) => BubblePage(categoryId: item.id)),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  late final gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
    mainAxisExtent: 56,
    maxCrossAxisExtent: 2 * Grid.smallCardWidth,
  );

  /// 打开帖子。停留满设置里的秒数才记为已读，提前返回不算。
  Future<void> _openPost(DynList item) async {
    final id = item.dynId;
    if (id == null) {
      return;
    }
    Timer? timer;
    if (Pref.bubbleReadEnable) {
      timer = Timer(Duration(seconds: Pref.bubbleReadDelay), () {
        if (!mounted) {
          return;
        }
        BubbleReadService.markRead(id);
      });
    }
    await ArticlePage.toArticlePage(id: id, type: .opus);
    timer?.cancel();
  }

  Widget _buildBody(
    BuildContext context,
    LoadingState<List<DynList>?> loadingState,
  ) {
    switch (loadingState) {
      case Loading():
        return const SliverFillRemaining(child: m3eLoading);
      case Success(:final response):
        if (response != null && response.isNotEmpty) {
          final theme = Theme.of(context);
          return SliverGrid.builder(
            gridDelegate: gridDelegate,
            itemBuilder: (context, index) {
              if (index == response.length - 1) {
                _controller.onLoadMore();
              }
              final item = response[index];
              return Material(
                type: .transparency,
                child: ListTile(
                  safeArea: false,
                  visualDensity: .standard,
                  // PageUtils.pushDynFromId(id: item.dynId);
                  onTap: () => _openPost(item),
                  title: Text(
                    item.title!,
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: item.read
                        ? TextStyle(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.45,
                            ),
                          )
                        : null,
                  ),
                  trailing: item.meta?.timeText == null
                      ? null
                      : Opacity(
                          opacity: item.read ? 0.5 : 1,
                          child: Text(
                            item.meta!.timeText!,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                ),
              );
            },
            itemCount: response.length,
          );
        }
        return HttpError(onReload: _controller.onReload);
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: _controller.onReload,
        );
    }
  }

  @override
  bool get wantKeepAlive => widget.categoryId != null;
}
