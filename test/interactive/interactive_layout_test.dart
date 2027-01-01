import 'dart:ui' show Offset, Rect, Size;

import 'package:PiliPlus/pages/video/interactive/interactive_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('互动浮层跟随播放控件', () {
    test('底部选项：控件收起时贴近视频底边', () {
      final Rect videoRect = Offset.zero & const Size(800, 450);
      final double offset = bottomChoicesOffset(
        areaHeight: 450,
        videoRect: videoRect,
        controlsVisible: false,
      );
      expect(offset, closeTo(450 * 0.045, 0.01));
    });

    test('底部选项：控件展开时上移让开进度条', () {
      final Rect videoRect = Offset.zero & const Size(800, 450);
      final double hidden = bottomChoicesOffset(
        areaHeight: 450,
        videoRect: videoRect,
        controlsVisible: false,
      );
      final double shown = bottomChoicesOffset(
        areaHeight: 450,
        videoRect: videoRect,
        controlsVisible: true,
      );
      expect(shown - hidden, kControlsBarHeight);
      expect(shown, greaterThan(kControlsBarHeight));
    });

    test('底部选项：黑边（画面未填满）也按控件让位', () {
      // 画面 16:9 放在更高区域里，上下有黑边。
      const Rect videoRect = Rect.fromLTWH(0, 100, 800, 450);
      final double base = bottomChoicesOffset(
        areaHeight: 650,
        videoRect: videoRect,
        controlsVisible: false,
      );
      expect(base, closeTo(100 + 450 * 0.045, 0.01));
      expect(
        bottomChoicesOffset(
          areaHeight: 650,
          videoRect: videoRect,
          controlsVisible: true,
        ),
        closeTo(base + kControlsBarHeight, 0.01),
      );
    });

    test('进度回溯入口：固定在顶栏下方并避开安全区', () {
      expect(backtrackEntryTop(safeTop: 0), kHeaderBarHeight + 6);
      expect(backtrackEntryLeft(safeLeft: 0), 12);
      expect(backtrackEntryLeft(safeLeft: 24), 36);
      expect(backtrackEntryTop(safeTop: 18), 18 + kHeaderBarHeight + 6);
      expect(
        backtrackEntryTop(safeTop: 0),
        greaterThan(kHeaderBarHeight),
        reason: '入口须在顶栏（含按钮与标题）下方，不能压住标题',
      );
    });

    test('倒计时浮层：控件展开时下移到头部按钮行之下', () {
      expect(countdownChipTop(controlsVisible: false), 12);
      expect(countdownChipTop(controlsVisible: true), kHeaderBarHeight);
    });

    test('顶部多一排 subactions 时入口继续下移', () {
      expect(
        backtrackEntryTop(safeTop: 0, extraHeader: 40),
        kHeaderBarHeight + 46,
      );
    });

    test('底部选项：窄屏退化为单列', () {
      expect(choiceColumns(usableWidth: 400), 2);
      expect(choiceColumns(usableWidth: 200), 1);
    });

    test('章节卡宽度按横屏/竖屏/窄窗自适应', () {
      expect(chapterCardWidth(800), 192);
      expect(chapterCardWidth(300, portrait: true), 136);
      expect(chapterCardWidth(200, portrait: true), 136);
      expect(chapterCardWidth(300), 156);
      expect(chapterCardWidth(800, narrow: true), 148);
      expect(chapterCardWidth(200, narrow: true), 116);
    });

    test('时间轴槽宽与当前节点焦点', () {
      expect(chapterSlotWidth(148), 160);
      expect(graphFocusFraction(hasRightBranches: true), 0.38);
      expect(graphFocusFraction(hasRightBranches: false), 0.5);
      final Offset focus = graphFocusPoint(const Size(400, 300), hasRightBranches: true);
      expect(focus.dx, closeTo(152, 0.01));
      expect(focus.dy, 150);
    });

    test('分支图 1:1 聚焦与适应全图缩放', () {
      expect(graphFocusScale(800), 1.0);
      expect(graphFocusScale(200), 1.0);
      expect(graphFocusScale(120), closeTo(120 * 0.75 / 148, 0.01));
      expect(graphFitScale(const Size(400, 300), const Size(800, 600)), closeTo(0.45, 0.01));
      expect(graphFitScale(const Size(800, 600), const Size(400, 300)), 1.0);
    });

    test('底部选项计入安全区与控件缓冲', () {
      const Rect videoRect = Rect.fromLTWH(0, 0, 800, 450);
      final double base = bottomChoicesOffset(areaHeight: 450, videoRect: videoRect, controlsVisible: false);
      final double padded = bottomChoicesOffset(areaHeight: 450, videoRect: videoRect, controlsVisible: false, safeBottom: 20, controlsGap: 12);
      expect(padded - base, 20);
      final double shown = bottomChoicesOffset(areaHeight: 450, videoRect: videoRect, controlsVisible: true, safeBottom: 20, controlsGap: 12);
      expect(shown - padded, kControlsBarHeight + 12);
    });
  });
}
