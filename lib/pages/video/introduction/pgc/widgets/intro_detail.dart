import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show tabBarScrollPhysics;
import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/models/common/stat_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_tag/data.dart';
import 'package:PiliPlus/pages/common/slide/common_slide_page.dart';
import 'package:PiliPlus/pages/pgc_review/view.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class PgcIntroPanel extends CommonSlidePage {
  final PgcInfoModel item;
  final List<VideoTagItem>? videoTags;

  const PgcIntroPanel({
    super.key,
    required this.item,
    super.enableSlide,
    this.videoTags,
  });

  @override
  State<PgcIntroPanel> createState() => _IntroDetailState();
}

class _IntroDetailState extends State<PgcIntroPanel>
    with TickerProviderStateMixin, CommonSlideMixin {
  late final ScrollController _controller;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _controller = ScrollController();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget buildPage() {
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: _tabController,
                  dividerHeight: 0,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(text: '详情'),
                    Tab(text: '点评'),
                  ],
                  onTap: (index) {
                    if (!_tabController.indexIsChanging) {
                      if (index == 0) {
                        _controller.animToTop();
                      }
                    }
                  },
                ),
              ),
              IconButton(
                tooltip: '关闭',
                icon: const Icon(Icons.close, size: 20),
                onPressed: Get.back,
              ),
              const SizedBox(width: 2),
            ],
          ),
          Expanded(
            child: enableSlide ? slideList() : buildList(),
          ),
        ],
      ),
    );
  }

  @override
  Widget buildList() {
    return TabBarView(
      controller: _tabController,
      physics: tabBarScrollPhysics,
      horizontalDragGestureRecognizer: horizontalDragGestureRecognizer,
      children: [
        KeepAliveWrapper(child: _buildInfo()),
        PgcReviewPage(
          name: widget.item.title!,
          mediaId: widget.item.mediaId,
        ),
      ],
    );
  }

  Widget _buildInfo() {
    final TextStyle smallTitle = TextStyle(
      fontSize: 12,
      color: theme.colorScheme.onSurface,
    );
    final TextStyle textStyle = TextStyle(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return CustomScrollView(
      controller: _controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        ViewSliverSafeArea.bottom(
          minLeft: 14,
          minRight: 14,
          minTop: 14,
          sliver: SliverList.list(
            children: [
              SelectionText(
                widget.item.title!,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 4),
              Row(
                spacing: 6,
                children: [
                  StatWidget(
                    type: StatType.play,
                    value: widget.item.stat!.view,
                  ),
                  StatWidget(
                    type: StatType.danmaku,
                    value: widget.item.stat!.danmaku,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                spacing: 6,
                children: [
                  if (widget.item.areas?.isNotEmpty ?? false)
                    Text(
                      widget.item.areas!.first.name!,
                      style: smallTitle,
                    ),
                  Text(
                    widget.item.publish!.pubTimeShow!,
                    style: smallTitle,
                  ),
                  Text(
                    widget.item.newEp!.desc!,
                    style: smallTitle,
                  ),
                ],
              ),
              if (widget.item.evaluate?.isNotEmpty == true) ...[
                const SizedBox(height: 20),
                Text(
                  '简介：',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                SelectionText(
                  widget.item.evaluate!,
                  style: textStyle,
                ),
              ],
              if (widget.item.actors?.isNotEmpty == true) ...[
                const SizedBox(height: 20),
                Text(
                  '演职人员：',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.item.actors!,
                  style: textStyle,
                ),
              ],
              if (widget.videoTags?.isNotEmpty == true) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.videoTags!
                      .map(
                        (item) => SearchText(
                          fontSize: 13,
                          text: item.tagName!,
                          onTap: (tagName) => Get.toNamed(
                            '/searchResult',
                            parameters: {'keyword': tagName},
                          ),
                          onLongPress: Utils.copyText,
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
