import 'dart:async' show Timer;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/button/style.dart';
import 'package:PiliPlus/common/widgets/flutter/dyn_tab_bar.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show ReloadScrollPhysics, platformAlwaysClampingPhysics;
import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_to_box_adapter.dart';
import 'package:PiliPlus/common/widgets/tap_region_surface.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/reply/reply_option_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/common/dyn/common_dyn_page.dart';
import 'package:PiliPlus/pages/common/dyn/dyn_layout.dart';
import 'package:PiliPlus/pages/common/dyn/like_list/controller.dart';
import 'package:PiliPlus/pages/common/dyn/like_list/view.dart';
import 'package:PiliPlus/pages/common/dyn/repost_list/controller.dart';
import 'package:PiliPlus/pages/common/dyn/repost_list/view.dart';
import 'package:PiliPlus/pages/dynamics/widgets/author_panel.dart';
import 'package:PiliPlus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:PiliPlus/pages/dynamics_create/view.dart';
import 'package:PiliPlus/pages/dynamics_detail/controller.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DynamicDetailPage extends StatefulWidget {
  const DynamicDetailPage({super.key});

  @override
  State<DynamicDetailPage> createState() => _DynamicDetailPageState();
}

class _DynamicDetailPageState extends CommonDynPageMultiState<DynamicDetailPage>
    with DynReplyLocateStateMixin {
  late final TabController tabController;
  @override
  late final DynamicDetailController controller;
  late final DynRepostController _repostController;
  late final DynLikeController _likeController;

  late final RxBool _isRefreshing = false.obs;

  void _stopRefresh() {
    if (!mounted) return;
    _isRefreshing.value = false;
  }

  void _onRefresh(Future<void> future) {
    _isRefreshing.value = true;
    future.whenComplete(_stopRefresh);
  }

  @override
  dynamic get arguments => {'item': controller.dynItem};

  @override
  void initState() {
    super.initState();
    tabController = TabController(
      length: DynType.values.length,
      initialIndex: DynType.reply.index,
      vsync: this,
    );

    final args = Get.arguments;
    final item = args['item'] as DynamicItemModel;
    final id = item.idStr.toString();
    if (args['viewComment'] == true || args.containsKey(rootRpIdKey)) {
      WidgetsBinding.instance.addPostFrameCallback(_jumpToComment);
    }
    final stat = item.modules.moduleStat;
    controller = Get.putOrFind<DynamicDetailController>(
      () => DynamicDetailController(count: stat?.comment?.count ?? -1),
      tag: id,
    );
    _repostController = Get.putOrFind<DynRepostController>(
      () => DynRepostController(id, count: stat?.forward?.count ?? -1),
      tag: id,
    );
    _likeController = Get.putOrFind<DynLikeController>(
      () => DynLikeController(id, count: stat?.like?.count ?? -1),
      tag: id,
    );
  }

  ScrollableState? _scrollable;

  @override
  void dispose() {
    _scrollable = null;
    tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectionTapRegionSurface(
      isScrolling: () => _scrollable?.shouldIgnorePointer ?? false,
      child: SimpleScaffold(
        appBar: _buildAppBar(),
        body: ViewSafeArea.horizontal(
          child: fabAnimWrapper(
            child: isPortrait ? _buildPortrait() : _buildHorizontal(),
          ),
        ),
        fab: SlideTransition(
          position: fabAnimation,
          child: _buildBottom(),
        ),
      ),
    );
  }

  void _onEdit() {
    final item = controller.dynItem;
    List<RichTextItem>? items;
    final moduleDynamic = item.modules.moduleDynamic;
    final desc = moduleDynamic?.desc;
    final opus = moduleDynamic?.major?.opus;

    Pair<int, String>? topic;
    if (moduleDynamic?.topic case final t?) {
      try {
        topic = Pair(first: t.id!, second: t.name!);
      } catch (_) {
        if (kDebugMode) rethrow;
      }
    }

    final richTextNodes = desc?.richTextNodes ?? opus?.summary?.richTextNodes;
    if (richTextNodes != null && richTextNodes.isNotEmpty) {
      items = <RichTextItem>[];
      final buffer = StringBuffer();
      try {
        for (final e in richTextNodes) {
          if (e.type == 'RICH_TEXT_NODE_TYPE_EMOJI') {
            items.add(
              RichTextItem(
                text: Style.placeHolder,
                rawText: e.origText,
                type: .emoji,
                range: TextRange(
                  start: buffer.length,
                  end: buffer.length + Style.placeHolder.length,
                ),
                emote: Emote(
                  url: e.emoji!.url!,
                  width: 22,
                ),
              ),
            );
            buffer.write(Style.placeHolder);
            continue;
          }
          final range = TextRange(
            start: buffer.length,
            end: buffer.length + e.origText!.length,
          );
          final item = switch (e.type) {
            'RICH_TEXT_NODE_TYPE_AT' => RichTextItem(
              text: e.origText!,
              type: .at,
              range: range,
              id: e.rid,
            ),
            'RICH_TEXT_NODE_TYPE_BV' ||
            'RICH_TEXT_NODE_TYPE_TOPIC' ||
            'RICH_TEXT_NODE_TYPE_LOTTERY' ||
            'RICH_TEXT_NODE_TYPE_VIEW_PICTURE' => RichTextItem(
              text: e.origText!,
              type: .common,
              range: range,
              id: e.rid,
            ),
            'RICH_TEXT_NODE_TYPE_VOTE' => RichTextItem(
              text: e.origText!,
              type: .vote,
              range: range,
              id: e.rid,
            ),
            _ => RichTextItem(
              text: e.origText!,
              range: range,
            ),
          };
          items.add(item);
          buffer.write(e.origText!);
        }

        bool isValid = true;
        int cursor = 0;
        for (final e in items) {
          final range = e.range;
          if (range.start == cursor) {
            cursor = range.end;
          } else {
            isValid = false;
            break;
          }
        }
        assert(isValid);
      } catch (e) {
        if (kDebugMode) rethrow;
      }
    } else {
      final text = desc?.text ?? opus?.summary?.text;
      if (text != null && text.isNotEmpty) {
        items = [
          RichTextItem.fromStart(text),
        ];
      }
    }
    ReplyOptionType? replyOption;
    if (controller.loadingState.value case Error(:final code)) {
      if (code == 12061 || code == 12002) {
        replyOption = .close;
      }
    }
    CreateDynPanel.onCreateDyn(
      context,
      title: opus?.title,
      items: items,
      pics: opus?.pics,
      topic: topic,
      replyOption: replyOption ?? .allow,
      isPrivate: item.modules.moduleAuthor?.badgeText != null,
      editConfig: (
        dynId: item.idStr,
        repostDynId: item.orig?.idStr,
      ),
      onSuccess: () {
        Timer(
          const Duration(milliseconds: 500),
          () async {
            if (!mounted) return;
            final res = await DynamicsHttp.dynamicDetail(id: item.idStr);
            if (res case Success(:final response)) {
              if (mounted) {
                controller.dynItem = response;
                setState(() {});
              }
            }
          },
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar() => AppBar(
    title: Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Obx(
        () {
          final showTitle = controller.showTitle.value;
          return AnimatedOpacity(
            opacity: showTitle ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: IgnorePointer(
              ignoring: !showTitle,
              child: AuthorPanel(
                item: controller.dynItem,
                isDetail: true,
                onSetPubSetting: controller.onSetPubSetting,
                onEdit: _onEdit,
                onSetReplySubject: controller.onSetReplySubject,
              ),
            ),
          );
        },
      ),
    ),
    actions: isPortrait ? null : [ratioWidget(), const SizedBox(width: 16)],
  );

  Widget _buildTabBar() {
    return SizedBox(
      height: 40,
      child: DynTabBar(
        padding: .zero,
        // isScrollable: true,
        indicatorSize: .tab,
        tabAlignment: .start,
        controller: tabController,
        labelPadding: const .symmetric(horizontal: 12),
        dividerColor: colorScheme.outline.withValues(alpha: 0.1),
        onTap: (value) {
          if (!tabController.indexIsChanging) {
            final positions = PrimaryScrollController.of(context).positions;
            if (positions.length == 1) {
              final postion = positions.single;
              if (postion.pixels >= postion.maxScrollExtent) {
                postion.jumpTo(postion.pixels);
              }
              switch (value) {
                case 0:
                  _onRefresh(_repostController.onRefresh());
                case 1:
                  _onRefresh(controller.onRefresh());
                case 2:
                  _onRefresh(_likeController.onRefresh());
              }
            } else if (positions.length > 1) {
              positions.elementAt(1).jumpTo(0);
            }
          }
        },
        tabs: DynType.values
            .map(
              (e) => Tab(
                child: Obx(() {
                  final count = switch (e) {
                    .repost => _repostController.count.value,
                    .reply => controller.count.value,
                    .like => _likeController.count.value,
                  };
                  return Text(
                    '${e.label}${count < 0 ? '' : ' ${NumUtils.numFormat(count)}'}',
                  );
                }),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildTabBody([bool isPortrait = true]) {
    Widget reply = CustomScrollView(
      primary: true,
      key: const PageStorageKey(DynType.reply),
      physics: ReloadScrollPhysics(
        controller: controller,
        parent: isPortrait ? platformAlwaysClampingPhysics : null,
      ),
      slivers: [
        buildReplyHeader(isPortrait),
        Obx(() => replyList(controller.loadingState.value)),
      ],
    );
    if (!isPortrait) {
      reply = refreshIndicator(onRefresh: controller.onRefresh, child: reply);
    }

    final child = TabBarView(
      controller: tabController,
      hitTestBehavior: .translucent,
      physics: const NeverScrollableScrollPhysics(),
      horizontalDragGestureRecognizer:
          CustomHorizontalDragGestureRecognizer.new,
      children: DynType.values
          .map(
            (e) => switch (e) {
              .repost => DynRepostPage(
                isPortrait: isPortrait,
                id: controller.dynItem.idStr,
                controller: _repostController,
              ),
              .reply => reply,
              .like => DynLikePage(
                isPortrait: isPortrait,
                id: controller.dynItem.idStr,
                controller: _likeController,
              ),
            },
          )
          .toList(),
    );
    if (isPortrait) {
      return Stack(
        clipBehavior: .none,
        children: [
          child,
          Positioned(
            left: 0,
            right: 0,
            top: displacement,
            child: RefreshIndicator_(isRefreshing: _isRefreshing),
          ),
        ],
      );
    }
    return child;
  }

  Widget _buildDynPanel() {
    return SliverToBoxWithOffsetAdapter(
      offset: 55,
      onVisibilityChanged: controller.showTitle.call,
      child: Builder(
        builder: (context) {
          _scrollable = Scrollable.maybeOf(context);
          return DynamicPanel(
            item: controller.dynItem,
            isDetail: true,
            isDetailPortraitW: isPortrait,
            onSetPubSetting: controller.onSetPubSetting,
            onEdit: _onEdit,
            onSetReplySubject: controller.onSetReplySubject,
          );
        },
      ),
    );
  }

  List<Widget> _headerSliverBuilder(
    BuildContext context,
    bool innerBoxIsScrolled,
  ) {
    return [_buildDynPanel()];
  }

  Widget _buildPortrait() {
    return DynLayout(
      left: NestedScrollView(
        scrollBehavior: const NoOverscrollIndicator(),
        headerSliverBuilder: _headerSliverBuilder,
        body: ScaffoldLayout(
          appBar: _buildTabBar(),
          body: _buildTabBody(),
        ),
      ),
    );
  }

  Widget _buildHorizontal() {
    return DynLayout(
      left: CustomScrollView(
        primary: true,
        slivers: [
          ViewSliverSafeArea.bottom(
            sliver: _buildDynPanel(),
          ),
        ],
      ),
      right: MiniScaffold(
        body: ScaffoldLayout(
          appBar: _buildTabBar(),
          body: _buildTabBody(false),
        ),
      ),
      ratio: controller.ratio,
    );
  }

  Widget _buildBottom() {
    if (!controller.showDynActionBar) {
      return fabButton;
    }

    final primary = colorScheme.primary;
    final outline = colorScheme.outline;
    final btnStyle = ButtonStyle(
      tapTargetSize: .padded,
      overlayColor: overlayColor(outline),
      foregroundColor: WidgetStatePropertyAll(outline),
      padding: const WidgetStatePropertyAll(.symmetric(horizontal: 15)),
    );

    Widget textIconButton({
      required IconData icon,
      required String text,
      required DynamicStat? stat,
      required ValueChanged<Color> onPressed,
      IconData? activatedIcon,
    }) {
      final bool status;
      final String count;
      if (stat != null) {
        status = stat.status ?? false;
        count = stat.count != null ? NumUtils.numFormat(stat.count) : text;
      } else {
        status = false;
        count = text;
      }
      final color = status ? primary : outline;
      final child = Icon(status ? activatedIcon : icon, size: 16, color: color);
      return TextButton.icon(
        icon: child,
        style: btnStyle,
        onPressed: () => onPressed(child.color!),
        label: Text(count, style: TextStyle(color: color)),
      );
    }

    final dynItem = controller.dynItem;
    final moduleStat = dynItem.modules.moduleStat;
    return Builder(
      builder: (context) {
        final padding = MediaQuery.viewPaddingOf(context);
        return Padding(
          padding: .only(left: padding.left, right: padding.right),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .end,
            children: [
              Padding(
                padding: const .only(
                  right: kFloatingActionButtonMargin,
                  bottom: kFloatingActionButtonMargin,
                ),
                child: replyButton,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: colorScheme.outline.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Padding(
                  padding: .only(bottom: padding.bottom),
                  child: Row(
                    children: [
                      Expanded(
                        child: Builder(
                          builder: (btnContext) {
                            final forward = moduleStat?.forward;
                            return textIconButton(
                              icon: FontAwesomeIcons.shareFromSquare,
                              text: '转发',
                              stat: forward,
                              onPressed: (_) => showModalBottomSheet(
                                context: context,
                                useSafeArea: true,
                                isScrollControlled: true,
                                builder: (context) => RepostPanel(
                                  item: dynItem,
                                  onSuccess: () {
                                    if (forward != null) {
                                      int count = forward.count ?? 0;
                                      forward.count = count + 1;
                                      btnContext.refresh();
                                    }
                                  },
                                  replyInfo: (
                                    oid: controller.oid,
                                    replyType: controller.replyType,
                                  ),
                                  mentionItem:
                                      dynItem.modules.moduleAuthor?.mentionItem,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Expanded(
                        child: textIconButton(
                          icon: CustomIcons.share_node,
                          text: '分享',
                          stat: null,
                          onPressed: (_) => ShareUtils.shareText(
                            '${HttpString.opusBaseUrl}/${controller.dynItem.idStr}',
                          ),
                        ),
                      ),
                      Expanded(
                        child: textIconButton(
                          icon: FontAwesomeIcons.comment,
                          text: '评论',
                          stat: moduleStat?.comment,
                          onPressed: _jumpToComment,
                        ),
                      ),
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            return textIconButton(
                              icon: FontAwesomeIcons.thumbsUp,
                              activatedIcon: FontAwesomeIcons.solidThumbsUp,
                              text: '点赞',
                              stat: moduleStat?.like,
                              onPressed: (iconColor) =>
                                  RequestUtils.onLikeDynamic(
                                    dynItem,
                                    iconColor == primary,
                                    context.refresh,
                                  ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget buildReplyHeader([bool isPortrait = true]) {
    final secondary = colorScheme.secondary;
    final child = Padding(
      padding: const .fromLTRB(12, 2.5, 6, 2.5),
      child: Obx(
        () {
          final sortType = controller.sortType.value;
          return Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              Text(sortType.desc),
              TextButton.icon(
                style: Style.buttonStyle.copyWith(
                  overlayColor: overlayColor(secondary),
                  foregroundColor: WidgetStatePropertyAll(secondary),
                ),
                onPressed: controller.queryBySort,
                icon: Icon(Icons.sort, size: 16, color: secondary),
                label: Text(
                  sortType.descShort,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          );
        },
      ),
    );
    return SliverFloatingHeaderWidget(
      backgroundColor: colorScheme.surface,
      child: child,
    );
  }

  void _jumpToComment([_]) {
    if (!isPortrait) return;
    try {
      final position = PrimaryScrollController.of(context).position;
      position.jumpTo(position.maxScrollExtent);
    } catch (_) {}
  }
}
