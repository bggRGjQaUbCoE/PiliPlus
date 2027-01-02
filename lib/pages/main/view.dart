import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/main/widgets/duo_status_backdrop.dart';
import 'package:PiliPlus/pages/main/widgets/ios_glass_navigation_view.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/desktop/tray_controller.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/ios/vertical_bar_edge.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends PopScopeState<MainApp>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final _mainController = Get.put(MainController());
  late EdgeInsets _padding;
  late ColorScheme _colorScheme;
  Brightness? _brightness;
  StreamSubscription<IOSNavigationLayout>? _navigationLayoutSubscription;

  @override
  bool get initCanPop => false;

  @override
  void initState() {
    super.initState();
    addObserverMobile(this);
    if (Platform.isIOS) {
      _navigationLayoutSubscription = IOSNavigationLayout.changes.listen(
        (layout) => _mainController.iosNavigationLayout.value = layout,
        onError: (Object error, StackTrace stack) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            context: ErrorDescription('while observing iOS navigation layout'),
          ),
        ),
      );
    }
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.init();
      TrayController.instance.init();
    }
    if (!Platform.isMacOS) {
      PiliScheme.init();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _padding = MediaQuery.viewPaddingOf(context);
    _colorScheme = ColorScheme.of(context);
    final brightness = _colorScheme.brightness;
    NetworkImgLayer.reduce =
        NetworkImgLayer.reduceLuxColor != null && brightness.isDark;
    if (PlatformUtils.isDesktop) {
      if (_brightness != brightness) {
        _brightness = brightness;
        nativeapi.Application.instance.setBrightness(
          brightness == .dark ? .dark : .light,
        );
      }
    }
    _mainController.isPortrait = MediaQuery.isPortraitOf(context);
  }

  @override
  void didPopNext() {
    addObserverMobile(this);
    _mainController
      ..checkUnreadDynamic()
      ..checkDefaultSearch(true)
      ..checkUnread(_mainController.useBottomNav);
    super.didPopNext();
  }

  @override
  void didPushNext() {
    removeObserverMobile(this);
    super.didPushNext();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _mainController
        ..checkUnreadDynamic()
        ..checkDefaultSearch(true)
        ..checkUnread(_mainController.useBottomNav);
    }
  }

  @override
  void dispose() {
    _navigationLayoutSubscription?.cancel();
    if (Platform.isMacOS) {
      HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    }
    if (PlatformUtils.isDesktop) {
      WindowController.instance.dispose();
      TrayController.instance.dispose();
    }
    removeObserverMobile(this);
    PiliScheme.listener?.cancel();
    GStorage.close();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    return event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyR &&
        HardwareKeyboard.instance.isMetaPressed &&
        _mainController.refreshRecommendations();
  }

  @pragma('vm:prefer-inline')
  static void _onBack() {
    if (Platform.isAndroid) {
      AndroidHelper.back();
    }
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (_mainController.directExitOnBack) {
      _onBack();
    } else {
      if (_mainController.selectedIndex.value != 0) {
        _mainController
          ..setIndex(0)
          ..barOffset?.value = 0.0
          ..showBottomBar?.value = true
          ..setSearchBar();
      } else {
        _onBack();
      }
    }
  }

  Widget? get _bottomNav {
    Widget? bottomNav;
    if (_mainController.navigationBars.length > 1) {
      if (_mainController.floatingNavBar) {
        bottomNav = Obx(
          () => FloatingNavigationBar(
            onDestinationSelected: _mainController.setIndex,
            selectedIndex: _mainController.selectedIndex.value,
            destinations: _mainController.navigationBars
                .map(
                  (e) => FloatingNavigationDestination(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      } else if (_mainController.enableMYBar) {
        bottomNav = Obx(
          () => NavigationBar(
            maintainBottomViewPadding: true,
            onDestinationSelected: _mainController.setIndex,
            selectedIndex: _mainController.selectedIndex.value,
            destinations: _mainController.navigationBars
                .map(
                  (e) => NavigationDestination(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    selectedIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      } else {
        bottomNav = Obx(
          () => BottomNavigationBar(
            currentIndex: _mainController.selectedIndex.value,
            onTap: _mainController.setIndex,
            iconSize: 16,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            type: .fixed,
            items: _mainController.navigationBars
                .map(
                  (e) => BottomNavigationBarItem(
                    label: e.label,
                    icon: _buildIcon(type: e),
                    activeIcon: _buildIcon(type: e, selected: true),
                  ),
                )
                .toList(),
          ),
        );
      }

      if (_mainController.hideBottomBar) {
        if (_mainController.barOffset case final barOffset?) {
          return Obx(
            () => FractionalTranslation(
              translation: Offset(0.0, barOffset.value / Style.topBarHeight),
              child: bottomNav,
            ),
          );
        }
        if (_mainController.showBottomBar case final showBottomBar?) {
          return Obx(
            () => AnimatedSlide(
              curve: Curves.easeInOutCubicEmphasized,
              duration: const Duration(milliseconds: 500),
              offset: Offset(0, showBottomBar.value ? 0 : 1),
              child: bottomNav,
            ),
          );
        }
      }
    }

    return bottomNav;
  }

  Widget _sideBar() {
    if (_mainController.navigationBars.length > 1) {
      if (MediaQuery.isTabletOf(context) && _mainController.optTabletNav) {
        return Padding(
          padding: const .only(top: 25),
          child: MediaQuery.removePadding(
            context: context,
            removeRight: true,
            child: Obx(
              () => DrawerTheme(
                data: DrawerThemeData(
                  width:
                      (_mainController.hideSideBarLabel ? 80 : 130) +
                      _padding.left,
                ),
                child: NavigationDrawer(
                  /// apply `lib/scripts/navigation_drawer.patch`
                  flex: 5,
                  backgroundColor: Colors.transparent,
                  onDestinationSelected: _mainController.setIndex,
                  selectedIndex: _mainController.selectedIndex.value,
                  header: Expanded(flex: 4, child: userAndSearchVertical()),
                  tilePadding: const .symmetric(vertical: 5, horizontal: 12),
                  indicatorShape: _mainController.hideSideBarLabel
                      ? const RoundedRectangleBorder(
                          borderRadius: .all(.circular(12)),
                        )
                      : const RoundedRectangleBorder(
                          borderRadius: .all(.circular(16)),
                        ),
                  children: _mainController.navigationBars
                      .map(
                        (e) => NavigationDrawerDestination(
                          label: _mainController.hideSideBarLabel
                              ? Semantics(
                                  label: e.label,
                                  child: const SizedBox.shrink(),
                                )
                              : Text(e.label),
                          icon: _buildIcon(type: e),
                          selectedIcon: _buildIcon(type: e, selected: true),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
        );
      }
      return Obx(
        () => NavigationRail(
          groupAlignment: 0.5,
          labelType: _mainController.hideSideBarLabel ? .none : .selected,
          leading: userAndSearchVertical(),
          backgroundColor: Colors.transparent,
          onDestinationSelected: _mainController.setIndex,
          selectedIndex: _mainController.selectedIndex.value,
          destinations: _mainController.navigationBars
              .map(
                (e) => NavigationRailDestination(
                  label: Text(e.label),
                  icon: _buildIcon(type: e),
                  selectedIcon: _buildIcon(type: e, selected: true),
                ),
              )
              .toList(),
        ),
      );
    }
    return Container(
      width: 80,
      margin: .only(top: 12 + _padding.top, left: _padding.left),
      child: userAndSearchVertical(),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(_buildLayout);

  Widget _buildLayout() {
    final layout = _mainController.iosNavigationLayout.value;
    final verticalBar = layout.verticalBar;
    final placement = _mainController.navigationPlacement;
    final systemTabs = placement == .verticalGlass || placement == .bottomGlass;
    final mediaQuery = MediaQuery.of(context);
    final inlineSearch = placement == .bottomGlass && _mainController.hasHome
        ? layout.inlineHeaderIn(
            mediaQuery.size,
            _padding,
            height: MainSearchHeader.inlineHeight,
            minWidth: MainSearchHeader.minInlineWidth,
          )
        : null;
    Widget child;
    if (_mainController.mainTabBarView) {
      child = TabBarView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        scrollDirection: placement == .sidebar ? .vertical : .horizontal,
        children: _mainController.navigationBars.map((i) => i.page).toList(),
      );
    } else {
      child = PageView(
        controller: _mainController.controller,
        physics: const NeverScrollableScrollPhysics(),
        children: _mainController.navigationBars.map((i) => i.page).toList(),
      );
    }

    Widget? sideBar;
    Widget? systemOverlay;
    Widget? bottomNav;
    final EdgeInsets padding;
    if (systemTabs) {
      padding = layout.contentPadding(_padding, mediaQuery.size);
      systemOverlay = Stack(
        fit: .expand,
        children: [
          if (verticalBar != null)
            DuoStatusBackdrop(layout: verticalBar)
          else
            const SizedBox.shrink(),
          if (_mainController.navigationBars.length > 1)
            Obx(
              () => IOSGlassNavigationView(
                items: _glassDestinations,
                hidden:
                    placement == .bottomGlass &&
                    (_mainController.showBottomBar?.value == false ||
                        (_mainController.barOffset?.value ?? 0) >=
                            Style.topBarHeight),
                onTap: _onGlassNavigationTap,
              ),
            ),
          if (inlineSearch != null) _inlineHomeSearch(inlineSearch),
        ],
      );
    } else if (_mainController.useBottomNav) {
      bottomNav = _bottomNav;
      if (bottomNav != null) {
        bottomNav = MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: bottomNav,
        );
      }
      padding = _padding.copyWith(bottom: 0);
    } else {
      sideBar = DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: _colorScheme.outline.withValues(alpha: 0.06),
            ),
          ),
        ),
        child: _sideBar(),
      );
      padding = .only(top: _padding.top, right: _padding.right);
    }

    child = Material(
      child: MainLayout(
        sideBar: sideBar,
        bottomNav: bottomNav,
        body: Padding(
          padding: padding,
          child: MediaQuery(
            data: systemTabs
                ? mediaQuery.removeViewPadding(removeTop: true)
                : mediaQuery,
            child: DuoHeaderInsets(
              padding: verticalBar?.headerPadding(_padding) ?? .zero,
              inlineSearch: inlineSearch != null,
              child: Column(
                children: [
                  if (verticalBar != null)
                    SizedBox(
                      height: Style.topBarHeight,
                      child: Padding(
                        padding: verticalBar.headerPadding(_padding),
                        child: MainSearchHeader(
                          mainController: _mainController,
                        ),
                      ),
                    ),
                  Expanded(
                    key: const ValueKey('main-tab-content'),
                    child: child,
                  ),
                ],
              ),
            ),
          ),
        ),
        systemOverlay: systemOverlay,
      ),
    );

    if (PlatformUtils.isMobile) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: _colorScheme.brightness,
          statusBarIconBrightness: _colorScheme.brightness.reverse,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: _colorScheme.brightness.reverse,
        ),
        child: child,
      );
    }

    return child;
  }

  Widget _inlineHomeSearch(Rect rect) => Obx(() {
    final index = _mainController.selectedIndex.value;
    if (_mainController.navigationBars[index] != .home) {
      return const SizedBox.shrink();
    }

    final home = _mainController.homeController;
    final offset = home.hideTopBar ? _mainController.barOffset?.value : null;
    final double opacity;
    if (offset != null) {
      opacity = (1 - offset / Style.topBarHeight).clamp(0, 1).toDouble();
    } else {
      opacity = home.hideTopBar && home.showTopBar?.value == false ? 0 : 1;
    }
    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(
        ignoring: opacity == 0,
        child: AnimatedOpacity(
          duration: offset == null
              ? const Duration(milliseconds: 300)
              : Duration.zero,
          opacity: opacity,
          child: MainSearchHeader(
            mainController: _mainController,
            inline: true,
          ),
        ),
      ),
    );
  });

  List<DuoNavigationItem> get _glassDestinations {
    final bars = _mainController.navigationBars;
    final selectedIndex = _mainController.selectedIndex.value;
    final dynCount = _mainController.dynCount.value;
    return [
      for (final (index, type) in bars.indexed)
        (
          id: type.name,
          label: type.label,
          symbol: switch (type) {
            .home => selectedIndex == index ? 'house.fill' : 'house',
            .dynamics =>
              selectedIndex == index ? 'play.rectangle.fill' : 'play.rectangle',
            .mine => selectedIndex == index ? 'person.fill' : 'person',
          },
          badge: type == .dynamics && dynCount > 0
              ? switch (_mainController.dynamicBadgeMode) {
                  .hidden => null,
                  .point => '',
                  .number => dynCount > 99 ? '99+' : dynCount.toString(),
                }
              : null,
          selected: selectedIndex == index,
        ),
    ];
  }

  void _onGlassNavigationTap(String id) {
    final index = _mainController.navigationBars.indexWhere(
      (bar) => bar.name == id,
    );
    if (index < 0) {
      throw ArgumentError.value(id, 'id', 'Unknown navigation destination');
    }
    _mainController.setIndex(index);
  }

  Widget _buildIcon({required NavigationBarType type, bool selected = false}) {
    final icon = selected ? type.selectIcon : type.icon;
    return type == .dynamics
        ? Obx(() {
            final dynCount = _mainController.dynCount.value;
            return Badge(
              isLabelVisible: dynCount > 0,
              label: _mainController.dynamicBadgeMode == .number
                  ? Text(dynCount.toString())
                  : null,
              padding: const .symmetric(horizontal: 6),
              child: icon,
            );
          })
        : icon;
  }

  Widget userAndSearchVertical() {
    return Column(
      children: [
        userAvatar(colorScheme: _colorScheme, mainController: _mainController),
        const SizedBox(height: 8),
        msgBadge(_mainController),
        IconButton(
          tooltip: '搜索',
          icon: const Icon(Icons.search_outlined, semanticLabel: '搜索'),
          onPressed: () => Get.toNamed('/search'),
        ),
      ],
    );
  }
}
