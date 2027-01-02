import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/pages/common/common_page.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel_layout.dart';
import 'package:PiliPlus/pages/dynamics_create/view.dart';
import 'package:PiliPlus/pages/dynamics_tab/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/ios/vertical_bar_edge.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide DraggableScrollableSheet;

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key});

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends CommonPageState<DynamicsPage>
    with AutomaticKeepAliveClientMixin {
  final _dynamicsController = Get.putOrFind(DynamicsController.new);
  late final MainController _mainController = Get.find<MainController>();

  @override
  bool get wantKeepAlive => true;

  Widget _createDynamicBtn(ColorScheme colorScheme, {bool isRight = true}) =>
      Container(
        width: 34,
        height: 34,
        margin: isRight ? const .only(right: 16) : const .only(left: 16),
        child: IconButton(
          tooltip: '发布动态',
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            backgroundColor: WidgetStatePropertyAll(
              colorScheme.secondaryContainer,
            ),
          ),
          onPressed: () => CreateDynPanel.onCreateDyn(context),
          icon: Icon(
            Icons.add,
            size: 18,
            color: colorScheme.onSecondaryContainer,
          ),
        ),
      );

  Widget _upPanel(ColorScheme colorScheme, UpPanelLayout layout) {
    final color = layout.isDrawer
        ? colorScheme.surface
        : layout.readable && !layout.isTop
        ? colorScheme.surfaceContainerLow
        : null;
    return Padding(
      key: const ValueKey('dynamics-followed-up'),
      padding: layout.clearance,
      child: Material(
        type: color == null ? .transparency : .canvas,
        color: color,
        child: SizedBox(
          width: layout.width,
          height: layout.height(MediaQuery.textScalerOf(context)),
          child: NotificationListener<ScrollEndNotification>(
            onNotification: (notification) {
              final metrics = notification.metrics;
              if (metrics.pixels >= metrics.maxScrollExtent - 300) {
                _dynamicsController.onLoadMore();
              }
              return false;
            },
            child: Obx(
              () =>
                  _buildUpPanel(_dynamicsController.loadingState.value, layout),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUpPanel(
    LoadingState<FollowUpModel> upState,
    UpPanelLayout layout,
  ) {
    return switch (upState) {
      Loading() => const SizedBox.shrink(),
      Success(:final response) => UpPanel(
        upData: response,
        dynamicsController: _dynamicsController,
        layout: layout,
      ),
      Error() => Center(
        child: IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: _dynamicsController.onReload,
        ),
      ),
    };
  }

  bool get checkPage =>
      _mainController.navigationBars[0] != .dynamics &&
      _mainController.selectedIndex.value == 0;

  @override
  bool onNotificationType1(UserScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType1(notification);
  }

  @override
  bool onNotificationType2(ScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType2(notification);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final sideClearance = DuoHeaderInsets.of(context);
    final isPortrait = MediaQuery.isPortraitOf(context);
    return Obx(() {
      final navigation = _mainController.iosNavigationLayout.value;
      final adaptForDuo =
          navigation.verticalBar != null ||
          (navigation.supportsGlassTabs &&
              navigation.regularWidth &&
              isPortrait);
      return LayoutBuilder(
        builder: (context, constraints) => _buildPage(
          ColorScheme.of(context),
          UpPanelLayout.forViewport(
            preference: _dynamicsController.upPanelPosition,
            width: constraints.maxWidth,
            adaptForDuo: adaptForDuo,
            sideClearance: sideClearance,
          ),
        ),
      );
    });
  }

  Widget _buildPage(ColorScheme colorScheme, UpPanelLayout layout) {
    Widget? drawer;
    Widget? endDrawer;
    Widget? fixedPanel;

    Widget? leading;
    Widget actions;

    final feed = tabBarView(
      controller: _dynamicsController.tabController,
      children: DynamicsTabType.values
          .map((e) => DynamicsTabPage(dynamicsType: e))
          .toList(),
    );

    switch (layout.position) {
      case .top || .leftFixed || .rightFixed:
        fixedPanel = _upPanel(colorScheme, layout);
        actions = _createDynamicBtn(colorScheme);
      case .leftDrawer:
        drawer = _upPanel(colorScheme, layout);
        actions = _createDynamicBtn(colorScheme);
        leading = const DrawerButton();
      case .rightDrawer:
        endDrawer = _upPanel(colorScheme, layout);
        leading = _createDynamicBtn(colorScheme, isRight: false);
        actions = const EndDrawerButton();
    }

    final panelLast = layout.position == .rightFixed;
    final child = Flex(
      direction: layout.isTop ? .vertical : .horizontal,
      children: [
        if (fixedPanel != null && !panelLast) fixedPanel,
        Expanded(key: const ValueKey('dynamics-feed'), child: feed),
        if (fixedPanel != null && panelLast) fixedPanel,
      ],
    );

    return Scaffold(
      primary: false,
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.transparent,
      appBar: PreferredSize(
        preferredSize: const .fromHeight(50),
        child: Padding(
          padding: DuoHeaderInsets.of(context),
          child: Row(
            children: [
              ?leading,
              Expanded(
                child: TabBar(
                  dividerHeight: 0,
                  isScrollable: true,
                  tabAlignment: .start,
                  dividerColor: Colors.transparent,
                  labelColor: colorScheme.primary,
                  indicatorColor: colorScheme.primary,
                  controller: _dynamicsController.tabController,
                  unselectedLabelColor: colorScheme.onSurface,
                  labelStyle:
                      TabBarTheme.of(context).labelStyle
                          ?.copyWith(fontSize: 13) ??
                      const TextStyle(fontSize: 13),
                  tabs: DynamicsTabType.values
                      .map((e) => Tab(text: e.label))
                      .toList(),
                  onTap: (index) {
                    if (!_dynamicsController.tabController.indexIsChanging) {
                      _dynamicsController.animateToTop();
                    }
                  },
                ),
              ),
              actions,
            ],
          ),
        ),
      ),
      drawer: drawer,
      endDrawer: endDrawer,
      body: onBuild(child),
    );
  }
}
