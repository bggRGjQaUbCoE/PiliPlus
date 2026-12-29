import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_constrained_cross_axis.dart';
import 'package:PiliPlus/common/widgets/sliver/trending_header.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/search/search_trending/list.dart';
import 'package:PiliPlus/pages/search_trending/controller.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;
import 'package:piliplus_share/resize_image/image.dart';

const _kMaxExtent = 640.0;
const _kHeaderRatio = 1125 / 528;

class SearchTrendingPage extends StatefulWidget {
  const SearchTrendingPage({super.key});

  @override
  State<SearchTrendingPage> createState() => _SearchTrendingPageState();
}

class _SearchTrendingPageState extends State<SearchTrendingPage> {
  final _controller = Get.putOrFind(SearchTrendingController.new);

  bool _isCentered = false;
  void _callback(bool isCentered) {
    if (_isCentered == isCentered) return;
    _isCentered = isCentered;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollRatio.refresh());
  }

  final RxDouble _scrollRatio = 0.0.obs;

  late ThemeData theme;
  ColorScheme get colorScheme => theme.colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      extendBodyBehindAppBar: true,
      appBar: Obx(
        () {
          final scrollRatio = _scrollRatio.value;
          final flag = _isCentered || scrollRatio >= 0.5;
          return AppBar(
            title: Opacity(
              opacity: scrollRatio,
              child: Text(
                'bilibili热搜',
                style: flag ? null : const TextStyle(color: Colors.white),
              ),
            ),
            backgroundColor: colorScheme.surface.withValues(alpha: scrollRatio),
            foregroundColor: flag ? null : Colors.white,
            systemOverlayStyle: flag
                ? null
                : const SystemUiOverlayStyle(
                    statusBarBrightness: .dark,
                    statusBarIconBrightness: .light,
                  ),
            shape: scrollRatio == 1
                ? Border(
                    bottom: BorderSide(
                      color: colorScheme.outline.withValues(alpha: 0.1),
                    ),
                  )
                : null,
          );
        },
      ),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          slivers: [
            CenteredSliverConstrainedCrossAxis(
              callback: _callback,
              maxExtent: _kMaxExtent,
              sliver: ViewSliverSafeArea.all(
                sliver: SliverMainAxisGroup(
                  slivers: [
                    Builder(
                      builder: (context) => TrendingHeader(
                        offset:
                            kToolbarHeight +
                            MediaQuery.viewPaddingOf(context).top,
                        onScrollRatioChanged: _scrollRatio.call,
                        child: AspectRatio(
                          aspectRatio: _kHeaderRatio,
                          child: ResizedImage.asset(
                            filterQuality: .low,
                            Assets.trendingBanner,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                    ),
                    Obx(() => _buildBody(_controller.loadingState.value)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<SearchTrendingItemModel>?> loadingState) {
    switch (loadingState) {
      case Loading _:
        return linearLoading;
      case Success(:final response):
        if (response != null && response.isNotEmpty) {
          final divider = Divider(
            height: 1,
            indent: 48,
            color: colorScheme.outline.withValues(alpha: 0.1),
          );
          return SliverList.separated(
            itemCount: response.length,
            itemBuilder: (context, index) {
              final item = response[index];
              return ListTile(
                dense: true,
                onTap: () => Get.toNamed(
                  '/searchResult',
                  parameters: {'keyword': item.keyword},
                ),
                leading: index < _controller.topCount
                    ? const Icon(
                        size: 17,
                        Icons.vertical_align_top_outlined,
                        color: Color(0xFFd1403e),
                      )
                    : Text(
                        '${index + 1 - _controller.topCount}',
                        style: TextStyle(
                          fontWeight: theme.bold,
                          color: ColourUtils.index2Color(
                            index - _controller.topCount,
                            colorScheme.outline,
                          ),
                          fontSize: 17,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.showName,
                        maxLines: 1,
                        overflow: .ellipsis,
                        strutStyle: const StrutStyle(height: 1, leading: 0),
                        style: const TextStyle(height: 1, fontSize: 15),
                      ),
                    ),
                    if (item.icon?.isNotEmpty == true) ...[
                      const SizedBox(width: 4),
                      CachedNetworkImage(
                        height: 16,
                        isCacheWidth: false,
                        gaplessPlayback: true,
                        imageUrl: ImageUtils.thumbnailUrl(item.icon!),
                      ),
                    ] else if (item.showLiveIcon == true) ...[
                      const SizedBox(width: 4),
                      Image.asset(
                        Assets.livingRect,
                        width: 51,
                        height: 16,
                        cacheHeight: 16.cacheSize(context),
                      ),
                    ],
                  ],
                ),
              );
            },
            separatorBuilder: (context, index) => divider,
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
}
