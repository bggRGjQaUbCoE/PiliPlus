import 'package:PiliPlus/common/widgets/button/toolbar_icon_button.dart';
import 'package:PiliPlus/pages/video/reply_new/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

/// UIAUDIT-A A1 / UIAUDIT-B B01：评论输入器工具条（分档收敛）。
///
/// 上游为无 Flexible 的纯 Row ≈ 348 dp。真机（adb 实测 `wm size`
/// 1440x3168 / Override density 768 ⇒ dpr 4.8 ⇒ 硬件逻辑宽 300 dp）：
/// uiScale 1.0 ⇒ 有效宽 300 dp 溢出 48 dp（「发送」只露一半）；
/// uiScale 1.15 ⇒ 有效宽 261 dp 溢出 87 dp（整颗出屏）。
///
/// 修复（分档收敛，用户裁定）：有效宽 < 340 dp 走窄档 —— 图标 36→32、间隙
/// 8→4、公式/转到动态收进更多面板，常驻入口保留表情/图片/@/+ 四个；有效宽
/// ≥ 340 dp 保持原布局。
///
/// 断言矩阵（主要档位 = (300,1.0) 与 (300,1.15)）：
/// - (300,1.0)/(300,1.15)/(320,1.3)：无溢出、「发送」right<=屏宽且 tap 可命中、
///   常驻四入口在、公式/转到动态不在工具条；
/// - (360,1.0)：宽档正对照，6 个入口全在、布局与改前一致；
/// - 同一有效宽 300：硬件 300×1.0 与 345×1.15 的工具条几何逐位相等
///   （字体/布局只取决于折算后的有效宽）。
///
/// 阴性对照（nc/b10-ui1-1）：去掉 ComposerToolbarRow 的分档（回到无 Flexible
/// 的裸 Row，6×36 图标 + 8 间隙）→ (300,1.0) RenderFlex overflow，本文件变红。
void main() {
  final enablePublish = true.obs;
  var publishCalls = 0;

  Finder filledButtonFinder() => find.byType(FilledButton);

  Widget icon(String tooltip) => ToolbarIconButton(
    tooltip: tooltip,
    selected: false,
    icon: const Icon(Icons.emoji_emotions, size: 22),
    onPressed: () {},
  );

  Widget host() => MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: ComposerToolbarRow(
          mainIcons: [icon('表情'), icon('图片'), icon('@'), icon('更多')],
          extraIcons: [icon('公式'), icon('转到动态')],
          enablePublish: enablePublish,
          onPublish: () => publishCalls++,
        ),
      ),
    ),
  );

  Future<void> pumpAt(
    WidgetTester tester, {
    required double hardwareWidth,
    required double uiScaleValue,
  }) async {
    publishCalls = 0;
    // 全局缩放口径：物理表面按 dpr=1 口径记成硬件宽、dpr = uiScale
    // ⇒ 布局有效宽 = 硬件宽 ÷ uiScale。
    tester.view.physicalSize = Size(hardwareWidth, 800);
    tester.view.devicePixelRatio = uiScaleValue;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host());
    await tester.pump();
  }

  Future<void> assertNarrow(
    WidgetTester tester, {
    required double hardwareWidth,
    required double uiScaleValue,
  }) async {
    await pumpAt(
      tester,
      hardwareWidth: hardwareWidth,
      uiScaleValue: uiScaleValue,
    );
    final layoutWidth = hardwareWidth / uiScaleValue;
    final scene =
        '硬件 ${hardwareWidth}dp / uiScale $uiScaleValue（有效宽 '
        '${layoutWidth.toStringAsFixed(1)}dp，窄档）';

    expect(
      tester.takeException(),
      isNull,
      reason: '$scene：不应有 RenderFlex overflow',
    );

    // 常驻入口至少四个：表情/图片/@/更多。
    for (final tooltip in ['表情', '图片', '@', '更多']) {
      expect(
        find.byTooltip(tooltip),
        findsOneWidget,
        reason: '$scene：常驻入口「$tooltip」必须在工具条上',
      );
    }
    // 窄档：公式 / 转到动态 收进更多面板，不在工具条。
    expect(
      find.byTooltip('公式'),
      findsNothing,
      reason: '$scene：窄档「公式」应收进更多面板',
    );
    expect(
      find.byTooltip('转到动态'),
      findsNothing,
      reason: '$scene：窄档「转到动态」应收进更多面板',
    );

    // 「发送」按钮必须整体在屏内且可点。
    final buttonRect = tester.getRect(filledButtonFinder());
    expect(
      buttonRect.right,
      lessThanOrEqualTo(layoutWidth + 0.5),
      reason: '$scene：发送按钮 right=${buttonRect.right} 超出有效宽',
    );
    await tester.tap(filledButtonFinder());
    await tester.pump();
    expect(publishCalls, 1, reason: '$scene：onPublish 应被触发');
  }

  testWidgets('(300, 1.0) 主要档：无溢出、发送可点、四常驻入口、公式/转到动态入面板', (
    tester,
  ) async {
    await assertNarrow(tester, hardwareWidth: 300, uiScaleValue: 1.0);
  });

  testWidgets('(300, 1.15) 主要档（用户真机态）：无溢出、发送可点、四常驻入口', (
    tester,
  ) async {
    await assertNarrow(tester, hardwareWidth: 300, uiScaleValue: 1.15);
  });

  testWidgets('(320, 1.3) 窄档复核：无溢出、发送可点', (tester) async {
    await assertNarrow(tester, hardwareWidth: 320, uiScaleValue: 1.3);
  });

  testWidgets('(360, 1.0) 宽档正对照：6 个入口全在工具条、布局与改前一致', (
    tester,
  ) async {
    await pumpAt(tester, hardwareWidth: 360, uiScaleValue: 1.0);
    expect(
      tester.takeException(),
      isNull,
      reason: '宽档 360：不应有 RenderFlex overflow',
    );
    for (final tooltip in ['表情', '图片', '@', '更多', '公式', '转到动态']) {
      expect(
        find.byTooltip(tooltip),
        findsOneWidget,
        reason: '宽档 360：入口「$tooltip」必须仍在工具条上',
      );
    }
    // 宽档按钮顺序与上游原布局一致：@ → 公式 → 更多 → 转到动态。
    const order = ['表情', '图片', '@', '公式', '更多', '转到动态'];
    final xs = [
      for (final tooltip in order) tester.getCenter(find.byTooltip(tooltip)).dx,
    ];
    for (var i = 0; i < xs.length - 1; i++) {
      expect(
        xs[i],
        lessThan(xs[i + 1]),
        reason: '宽档 360：按钮「${order[i]}」应在「${order[i + 1]}」左侧',
      );
    }
    final buttonRect = tester.getRect(filledButtonFinder());
    expect(
      buttonRect.right,
      lessThanOrEqualTo(360 + 0.5),
      reason: '宽档 360：发送按钮应在屏内',
    );
  });

  testWidgets('同一有效宽 300：硬件 300×1.0 与 345×1.15 的工具条几何逐位相等', (
    tester,
  ) async {
    Future<(Rect, int, int)> measure(
      double hardwareWidth,
      double uiScaleValue,
    ) async {
      await pumpAt(
        tester,
        hardwareWidth: hardwareWidth,
        uiScaleValue: uiScaleValue,
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'uiScale $uiScaleValue：工具条不应溢出',
      );
      return (
        tester.getRect(filledButtonFinder()),
        find.byTooltip('表情').evaluate().length,
        find.byTooltip('公式').evaluate().length,
      );
    }

    final at10 = await measure(300, 1.0);
    final atScaled = await measure(345, 1.15);
    expect(
      atScaled,
      at10,
      reason: '有效宽（硬件 ÷ 缩放）相同则工具条几何必须相同：$at10 vs $atScaled',
    );
  });
}
