import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/pages/main/widgets/duo_status_backdrop.dart';
import 'package:PiliPlus/pages/main/widgets/ios_glass_navigation_view.dart';
import 'package:PiliPlus/utils/ios/vertical_bar_edge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _cover = Size(466, 678);
const _landscape = Size(951, 669);
const _portrait = Size(669, 951);
const _coverLayout = IOSNavigationLayout(
  supportsGlassTabs: true,
  verticalBar: IOSVerticalBarLayout(
    .right,
    Rect.fromLTRB(382 / 466, 0, 1, 174 / 678),
  ),
);
const _landscapeLayout = IOSNavigationLayout(
  supportsGlassTabs: true,
  regularWidth: true,
  verticalBar: IOSVerticalBarLayout(
    .right,
    Rect.fromLTRB(867 / 951, 0, 1, 174 / 669),
  ),
);
const _portraitLayout = IOSNavigationLayout(
  supportsGlassTabs: true,
  regularWidth: true,
  topObstruction: 56 / 951,
);
const _bodyKey = ValueKey('body');
const _tabs = <DuoNavigationItem>[
  (
    id: 'home',
    label: '首页',
    symbol: 'house',
    badge: null,
    selected: false,
  ),
  (
    id: 'dynamics',
    label: '动态',
    symbol: 'play.rectangle.fill',
    badge: '3',
    selected: true,
  ),
];

void main() {
  test('portrait header shares the status row without using a second row', () {
    const layout = IOSNavigationLayout(
      supportsGlassTabs: true,
      regularWidth: true,
      topObstruction: 60 / 951,
      inlineHeader: IOSInlineHeaderLayout(
        Rect.fromLTRB(488 / 669, 10 / 951, 651 / 669, 46 / 951),
        [
          Rect.fromLTRB(14 / 669, 10 / 951, 88 / 669, 46 / 951),
          Rect.fromLTRB(409 / 669, 8 / 951, 446 / 669, 45 / 951),
        ],
      ),
    );
    const safeArea = EdgeInsets.only(top: 92, bottom: 34);
    final slot = layout.inlineHeaderIn(
      _portrait,
      safeArea,
      height: 44,
      minWidth: 188,
    )!;

    expect(slot.center.dy, closeTo(28, 0.001));
    expect(slot.height, 44);
    expect(slot.left, closeTo(96, 0.001));
    expect(slot.right, closeTo(401, 0.001));
    expect(
      slot.bottom,
      lessThan(layout.contentPadding(safeArea, _portrait).top),
    );
    expect(
      layout.inlineHeaderIn(_landscape, safeArea, height: 44, minWidth: 188),
      isNull,
    );
  });

  test('a full or too-short system band keeps the existing header', () {
    const filled = IOSNavigationLayout(
      supportsGlassTabs: true,
      regularWidth: true,
      inlineHeader: IOSInlineHeaderLayout(
        Rect.fromLTRB(0, 0, 1, 60 / 951),
        [],
      ),
    );
    const short = IOSNavigationLayout(
      supportsGlassTabs: true,
      regularWidth: true,
      inlineHeader: IOSInlineHeaderLayout(
        Rect.fromLTRB(488 / 669, 4 / 951, 651 / 669, 36 / 951),
        [],
      ),
    );
    expect(
      filled.inlineHeaderIn(
        _portrait,
        const EdgeInsets.only(top: 60),
        height: 44,
        minWidth: 188,
      ),
      isNull,
    );
    expect(
      short.inlineHeaderIn(
        _portrait,
        const EdgeInsets.only(top: 40),
        height: 44,
        minWidth: 188,
      ),
      isNull,
    );
  });

  testWidgets('one system tab controller survives all three Duo layouts', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late String tabChannel;
    var creationCount = 0;
    Map<String, Object?>? latestConfiguration;
    const sideTouchRegion = [0.85, 0.4, 0.99, 0.8];
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        creationCount++;
        final arguments = call.arguments as Map;
        expect(arguments['viewType'], IOSGlassNavigationView.viewType);
        tabChannel = '${arguments['viewType']}/${arguments['id']}';
        messenger.setMockMethodCallHandler(MethodChannel(tabChannel), (
          call,
        ) async {
          expect(call.method, 'update');
          latestConfiguration = Map<String, Object?>.from(
            call.arguments as Map,
          );
          return sideTouchRegion;
        });
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final selections = <String>[];
    var bodyTaps = 0;
    final body = GestureDetector(
      key: _bodyKey,
      behavior: .opaque,
      onTap: () => bodyTaps++,
    );
    final bar = find.byType(IOSGlassNavigationView);
    final bodyFinder = find.byKey(_bodyKey);

    Future<void> resize(
      Size size,
      EdgeInsets insets,
      IOSNavigationLayout layout,
    ) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(_app(body, size, insets, layout, selections.add));
      await tester.pumpAndSettle();
      expect(tester.getSize(bar), size);
      expect(tester.getSize(bodyFinder).width, size.width);
    }

    await resize(
      _cover,
      const EdgeInsets.only(right: 84, bottom: 34),
      _coverLayout,
    );
    final originalBody = tester.element(bodyFinder);
    final originalBar = tester.element(bar);
    expect(tester.getTopLeft(bodyFinder).dy, 0);
    await tester.tapAt(const Offset(450, 620));
    await tester.tapAt(const Offset(446, 100));
    await tester.tapAt(const Offset(445, 330));
    expect(bodyTaps, 1);

    await resize(
      _landscape,
      const EdgeInsets.only(right: 84, bottom: 24),
      _landscapeLayout,
    );
    expect(tester.element(bodyFinder), same(originalBody));
    expect(tester.element(bar), same(originalBar));

    await resize(
      _portrait,
      const EdgeInsets.only(top: 112, bottom: 34),
      _portraitLayout,
    );
    expect(tester.element(bodyFinder), same(originalBody));
    expect(tester.element(bar), same(originalBar));
    expect(tester.getTopLeft(bodyFinder).dy, closeTo(56, 0.01));
    expect(find.byType(DuoStatusBackdrop), findsNothing);
    expect(creationCount, 1);
    expect(
      latestConfiguration?['items'],
      contains(
        equals(
          {
            'id': 'dynamics',
            'label': '动态',
            'symbol': 'play.rectangle.fill',
            'badge': '3',
            'selected': true,
          },
        ),
      ),
    );

    await messenger.handlePlatformMessage(
      tabChannel,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('touchRegion', [0.04, 0.9, 0.96, 0.98]),
      ),
      null,
    );
    await tester.pump();
    await tester.tapAt(const Offset(633, 380));
    await tester.tapAt(const Offset(330, 898));
    expect(bodyTaps, 2);

    await messenger.handlePlatformMessage(
      tabChannel,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('tap', 'home'),
      ),
      null,
    );
    expect(selections, ['home']);
  });

  test(
    'placement follows UIKit for all Duo poses and preserves legacy fallback',
    () {
      expect(
        _coverLayout.placement(isPortrait: true, prefersSidebar: true),
        MainNavigationPlacement.verticalGlass,
      );
      expect(
        _landscapeLayout.placement(isPortrait: false, prefersSidebar: true),
        MainNavigationPlacement.verticalGlass,
      );
      expect(
        _portraitLayout.placement(isPortrait: true, prefersSidebar: true),
        MainNavigationPlacement.bottomGlass,
      );
      expect(
        const IOSNavigationLayout().placement(
          isPortrait: true,
          prefersSidebar: false,
        ),
        MainNavigationPlacement.bottom,
      );
      expect(
        const IOSNavigationLayout(supportsGlassTabs: true).placement(
          isPortrait: true,
          prefersSidebar: true,
        ),
        MainNavigationPlacement.sidebar,
      );
    },
  );
}

Widget _app(
  Widget body,
  Size size,
  EdgeInsets insets,
  IOSNavigationLayout layout,
  ValueChanged<String> onTap,
) {
  final data = MediaQueryData(size: size, padding: insets, viewPadding: insets);
  return MaterialApp(
    home: MediaQuery(
      data: data,
      child: Material(
        child: MainLayout(
          sideBar: null,
          bottomNav: null,
          body: Padding(
            padding: layout.contentPadding(insets, size),
            child: MediaQuery(
              data: data.removeViewPadding(removeTop: true),
              child: body,
            ),
          ),
          systemOverlay: Stack(
            fit: .expand,
            children: [
              if (layout.verticalBar case final verticalBar?)
                DuoStatusBackdrop(layout: verticalBar)
              else
                const SizedBox.shrink(),
              IOSGlassNavigationView(items: _tabs, onTap: onTap),
            ],
          ),
        ),
      ),
    ),
  );
}
