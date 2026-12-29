import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/custom_height_widget.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/pages/common/common_page.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/ios/vertical_bar_edge.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends CommonPageState<HomePage>
    with AutomaticKeepAliveClientMixin {
  late ColorScheme _colorScheme;
  bool _inlineSearch = false;
  final _homeController = Get.putOrFind(HomeController.new);
  final _mainController = Get.find<MainController>();

  @override
  bool get needsCorrection => _homeController.hideTopBar && !_inlineSearch;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _colorScheme = ColorScheme.of(context);
    _inlineSearch = DuoHeaderInsets.hasInlineSearch(context);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    Widget tabBar;
    if (_homeController.tabs.length > 1) {
      tabBar = Padding(
        padding: const EdgeInsets.only(top: 4),
        child: SizedBox(
          height: 42,
          width: double.infinity,
          child: TabBar(
            controller: _homeController.tabController,
            tabs: _homeController.tabs.map((e) => Tab(text: e.label)).toList(),
            isScrollable: true,
            dividerColor: Colors.transparent,
            dividerHeight: 0,
            splashBorderRadius: Style.mdRadius,
            tabAlignment: TabAlignment.center,
            onTap: (_) {
              feedBack();
              if (!_homeController.tabController.indexIsChanging) {
                _homeController.animateToTop();
              }
            },
          ),
        ),
      );
      if (_homeController.hideTopBar &&
          _mainController.barHideType == .instant) {
        tabBar = Material(color: _colorScheme.surface, child: tabBar);
      }
    } else {
      tabBar = const SizedBox(height: 6);
    }
    return Column(
      children: [
        if (!_inlineSearch && MediaQuery.isPortraitOf(context))
          Obx(
            () => _mainController.useBottomNav
                ? customAppBar()
                : const SizedBox.shrink(),
          ),
        Padding(padding: DuoHeaderInsets.of(context), child: tabBar),
        Expanded(
          child: onBuild(
            tabBarView(
              controller: _homeController.tabController,
              children: _homeController.tabs.map((e) => e.page).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget customAppBar() {
    final child = MainSearchHeader(mainController: _mainController);
    if (_homeController.hideTopBar) {
      if (_mainController.barOffset case final barOffset?) {
        return Obx(() {
          final offset = barOffset.value;
          return CustomHeightWidget(
            offset: Offset(0, -offset),
            height: Style.topBarHeight - offset,
            child: child,
          );
        });
      }
      if (_homeController.showTopBar case final showTopBar?) {
        return Obx(() {
          final showSearchBar = showTopBar.value;
          return AnimatedOpacity(
            opacity: showSearchBar ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: AnimatedContainer(
              curve: Curves.easeInOutCubicEmphasized,
              duration: const Duration(milliseconds: 500),
              height: showSearchBar ? Style.topBarHeight : 0,
              child: child,
            ),
          );
        });
      }
    }
    return SizedBox(height: Style.topBarHeight, child: child);
  }
}

class MainSearchHeader extends StatelessWidget {
  const MainSearchHeader({
    super.key,
    required this.mainController,
    this.inline = false,
  });

  static const inlineHeight = 44.0;
  static const minInlineWidth = 188.0;

  final MainController mainController;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final home = mainController.hasHome ? mainController.homeController : null;
    final avatar = userAvatar(
      colorScheme: colors,
      mainController: mainController,
    );
    return Padding(
      padding: inline
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(14, 6, 14, 0),
      child: Row(
        children: [
          _searchBar(colors, home),
          const SizedBox(width: 4),
          msgBadge(mainController),
          const SizedBox(width: 8),
          if (inline)
            SizedBox.square(dimension: inlineHeight, child: avatar)
          else
            avatar,
        ],
      ),
    );
  }

  Widget _searchBar(ColorScheme colors, HomeController? home) {
    const borderRadius = BorderRadius.all(Radius.circular(25));
    final hintStyle = TextStyle(color: colors.outline);
    return Expanded(
      child: SizedBox(
        height: inlineHeight,
        child: Material(
          borderRadius: borderRadius,
          color: colors.onSecondaryContainer.withValues(alpha: 0.05),
          child: InkWell(
            borderRadius: borderRadius,
            splashColor: colors.primaryContainer.withValues(alpha: 0.3),
            onTap: () => Get.toNamed(
              '/search',
              parameters: home != null && home.enableSearchWord
                  ? {'hintText': home.defaultSearch.value}
                  : null,
            ),
            child: Row(
              children: [
                const SizedBox(width: 14),
                Icon(
                  Icons.search_outlined,
                  color: colors.onSecondaryContainer,
                  semanticLabel: '搜索',
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: home == null
                      ? Text('搜索', style: hintStyle)
                      : Obx(
                          () => Text(
                            home.defaultSearch.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: hintStyle,
                          ),
                        ),
                ),
                const SizedBox(width: 5),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget userAvatar({
  required ColorScheme colorScheme,
  required MainController mainController,
}) {
  return Semantics(
    label: "我的",
    child: Obx(() {
      if (mainController.accountService.isLogin.value) {
        return Stack(
          alignment: .center,
          clipBehavior: .none,
          children: [
            NetworkImgLayer(
              type: .avatar,
              width: 34,
              height: 34,
              src: mainController.accountService.face.value,
            ),
            Positioned.fill(
              child: Material(
                type: .transparency,
                child: InkWell(
                  onTap: mainController.toMinePage,
                  splashColor: colorScheme.primaryContainer.withValues(
                    alpha: 0.3,
                  ),
                  customBorder: const CircleBorder(),
                ),
              ),
            ),
            Positioned(
              right: -4,
              bottom: -4,
              child: Obx(
                () => MineController.anonymity.value
                    ? IgnorePointer(
                        child: Container(
                          padding: const .all(2),
                          decoration: BoxDecoration(
                            shape: .circle,
                            color: colorScheme.secondaryContainer,
                          ),
                          child: Icon(
                            size: 14,
                            MdiIcons.incognito,
                            color: colorScheme.onSecondaryContainer,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        );
      }
      return SizedBox(
        width: 38,
        height: 38,
        child: IconButton(
          tooltip: '点击登录',
          style: IconButton.styleFrom(
            padding: .zero,
            backgroundColor: colorScheme.onInverseSurface,
          ),
          onPressed: mainController.toMinePage,
          icon: Icon(
            Icons.person_rounded,
            size: 22,
            color: colorScheme.primary,
          ),
        ),
      );
    }),
  );
}

Widget msgBadge(MainController mainController) {
  return Obx(() {
    if (mainController.accountService.isLogin.value) {
      final count = mainController.msgUnReadCount.value;
      final isNumBadge = mainController.msgBadgeMode == .number;
      return IconButton(
        tooltip: '消息',
        onPressed: mainController.openMessages,
        icon: Badge(
          isLabelVisible:
              mainController.msgBadgeMode != .hidden && count != null,
          alignment: isNumBadge
              ? const Alignment(0.0, -0.85)
              : const Alignment(1.0, -0.85),
          label: isNumBadge && count != null ? Text(count) : null,
          child: const Icon(Icons.notifications_none),
        ),
      );
    }
    return const SizedBox.shrink();
  });
}
