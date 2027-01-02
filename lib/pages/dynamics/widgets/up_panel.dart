import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel_layout.dart';
import 'package:PiliPlus/pages/live_follow/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class UpPanel extends StatefulWidget {
  const UpPanel({
    super.key,
    required this.upData,
    required this.dynamicsController,
    required this.layout,
  });

  final FollowUpModel upData;
  final DynamicsController dynamicsController;
  final UpPanelLayout layout;

  @override
  State<UpPanel> createState() => _UpPanelState();
}

class _UpPanelState extends State<UpPanel> {
  late final controller = widget.dynamicsController;
  bool get isTop => widget.layout.isTop;

  void toFollowPage() => Get.to(const LiveFollowPage());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final upData = widget.upData;
    final upList = upData.upList;
    final liveList = upData.liveUsers?.items;
    return CustomScrollView(
      key: widget.layout.readable
          ? PageStorageKey(isTop ? 'followed-up-strip' : 'followed-up-list')
          : null,
      scrollDirection: isTop ? .horizontal : .vertical,
      physics: const AlwaysScrollableScrollPhysics(),
      controller: controller.scrollController,
      slivers: [
        if (widget.layout.readable)
          SliverToBoxAdapter(
            child: isTop
                ? const SizedBox(width: 12)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text(
                      '关注的 UP 主',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
          ),
        SliverToBoxAdapter(
          child: _liveToggle(theme, upData.liveUsers?.count ?? 0),
        ),
        if (controller.showLiveUp && liveList != null && liveList.isNotEmpty)
          SliverList.builder(
            itemCount: liveList.length,
            itemBuilder: (context, index) {
              return upItemBuild(theme, liveList[index]);
            },
          ),
        SliverToBoxAdapter(
          child: upItemBuild(theme, UpItem(face: '', uname: '全部动态', mid: -1)),
        ),
        SliverToBoxAdapter(
          child: Obx(
            () => upItemBuild(
              theme,
              UpItem(
                uname: '我',
                face: controller.accountService.face.value,
                mid: Accounts.main.mid,
              ),
            ),
          ),
        ),
        if (upList != null && upList.isNotEmpty)
          SliverList.builder(
            itemCount: upList.length,
            itemBuilder: (context, index) {
              return upItemBuild(theme, upList[index]);
            },
          ),
        if (!isTop)
          SliverToBoxAdapter(
            child: SizedBox(height: widget.layout.readable ? 100 : 200),
          ),
      ],
    );
  }

  Widget _liveToggle(ThemeData theme, int count) {
    void toggle() => setState(() {
      controller.showLiveUp = !controller.showLiveUp;
    });

    final onSecondaryTap = PlatformUtils.isMobile ? null : toFollowPage;
    if (widget.layout.readable) {
      return FollowedUpTile(
        name: '直播 $count',
        avatar: Icon(
          controller.showLiveUp ? Icons.expand_less : Icons.expand_more,
          size: 20,
          color: theme.colorScheme.primary,
        ),
        stripWidth: widget.layout.stripCardWidth,
        selected: controller.showLiveUp,
        onTap: toggle,
        onLongPress: toFollowPage,
        onSecondaryTap: onSecondaryTap,
      );
    }

    return InkWell(
      onTap: toggle,
      onLongPress: toFollowPage,
      onSecondaryTap: onSecondaryTap,
      child: Container(
        alignment: .center,
        height: isTop ? 76 : 60,
        padding: isTop ? const .only(left: 12, right: 6) : null,
        child: Text.rich(
          textAlign: .center,
          style: TextStyle(
            fontSize: 13,
            color: theme.colorScheme.primary,
          ),
          TextSpan(
            children: [
              TextSpan(text: 'Live($count)'),
              if (!isTop) const TextSpan(text: '\n'),
              WidgetSpan(
                alignment: .middle,
                child: Icon(
                  isTop
                      ? controller.showLiveUp
                            ? Icons.keyboard_arrow_right
                            : Icons.keyboard_arrow_left
                      : controller.showLiveUp
                      ? Icons.expand_less
                      : Icons.expand_more,
                  size: isTop ? 14 : 12,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onSelect(UpItem item) {
    item.hasUpdate = false;
    controller.onSelectUp(item.mid);
    setState(() {});
  }

  Widget upItemBuild(ThemeData theme, UpItem item) {
    final currentMid = controller.currentMid;
    final isLive = item is LiveUserItem;
    final isCurrent = isLive || currentMid == item.mid || currentMid == -1;
    final denseSidebar = widget.layout.denseSidebar;
    final avatarSize = denseSidebar ? 30.0 : 38.0;

    final isAll = item.mid == -1;
    void toMemberPage() => Get.toNamed('/member?mid=${item.mid}');

    Widget avatar;
    if (isAll) {
      avatar = DecoratedBox(
        decoration: const BoxDecoration(
          shape: .circle,
          color: Color(0xFF5CB67B),
        ),
        child: Image.asset(
          width: avatarSize,
          height: avatarSize,
          cacheWidth: avatarSize.cacheSize(context),
          Assets.logo2,
          color: Colors.white,
        ),
      );
    } else {
      avatar = Padding(
        padding: .symmetric(horizontal: denseSidebar ? 2 : 4),
        child: NetworkImgLayer(
          width: avatarSize,
          height: avatarSize,
          src: item.face,
          type: .avatar,
        ),
      );
      if (isLive) {
        avatar = Stack(
          clipBehavior: .none,
          children: [
            avatar,
            Positioned(
              top: isLive && !isTop ? -5 : 0,
              right: -6,
              child: Badge(
                label: const Text(' Live '),
                textColor: theme.colorScheme.onSecondaryContainer,
                backgroundColor: theme.colorScheme.secondaryContainer
                    .withValues(alpha: 0.75),
              ),
            ),
          ],
        );
      } else if (item.hasUpdate ?? false) {
        avatar = Stack(
          clipBehavior: .none,
          children: [
            avatar,
            Positioned(
              top: 0,
              right: 4,
              child: Badge(
                smallSize: 8,
                backgroundColor: theme.colorScheme.primary,
              ),
            ),
          ],
        );
      }
    }

    void onTap() {
      feedBack();
      if (isLive) {
        PageUtils.toLiveRoom(item.roomId);
      } else {
        _onSelect(item);
      }
    }

    final onLongPress = isAll ? null : toMemberPage;
    final onSecondaryTap = !isAll && !PlatformUtils.isMobile
        ? toMemberPage
        : null;
    if (widget.layout.readable) {
      return FollowedUpTile(
        name: item.uname ?? 'UID ${item.mid}',
        avatar: avatar,
        stripWidth: widget.layout.stripCardWidth,
        selected: !isLive && currentMid == item.mid,
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTap: onSecondaryTap,
      );
    }

    return SizedBox(
      height: 76,
      width: isTop ? 70 : null,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTap: onSecondaryTap,
        child: Opacity(
          opacity: isCurrent ? 1 : 0.6,
          child: Column(
            spacing: 4,
            mainAxisSize: .min,
            mainAxisAlignment: .center,
            children: [
              avatar,
              Padding(
                padding: const .symmetric(horizontal: 4),
                child: Text(
                  isTop ? '${item.uname}\n' : item.uname!,
                  maxLines: 2,
                  textAlign: .center,
                  overflow: .ellipsis,
                  style: TextStyle(
                    color: currentMid == item.mid
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline,
                    height: 1.1,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FollowedUpTile extends StatelessWidget {
  const FollowedUpTile({
    super.key,
    required this.name,
    required this.avatar,
    required this.selected,
    required this.onTap,
    this.stripWidth,
    this.onLongPress,
    this.onSecondaryTap,
  });

  final String name;
  final Widget avatar;
  final double? stripWidth;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final width = stripWidth;
    final compact = width != null;
    return Padding(
      padding: compact
          ? const EdgeInsets.fromLTRB(0, 4, 8, 4)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: selected
            ? colors.secondaryContainer
            : compact
            ? colors.surfaceContainerLow
            : Colors.transparent,
        borderRadius: Style.mdRadius,
        clipBehavior: .antiAlias,
        child: Semantics(
          selected: selected,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            onSecondaryTap: onSecondaryTap,
            child: ConstrainedBox(
              constraints: width != null
                  ? BoxConstraints(maxWidth: width)
                  : const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: compact ? .min : .max,
                  spacing: 8,
                  children: [
                    avatar,
                    Flexible(
                      child: Text(
                        name,
                        maxLines: compact
                            ? UpPanelLayout.stripNameLines(
                                MediaQuery.textScalerOf(context),
                              )
                            : null,
                        overflow: compact ? .ellipsis : .visible,
                        style: TextStyle(
                          color: selected
                              ? colors.onSecondaryContainer
                              : colors.onSurface,
                          fontSize: UpPanelLayout.nameSize,
                          height: UpPanelLayout.nameLineHeight,
                          fontWeight: selected ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
