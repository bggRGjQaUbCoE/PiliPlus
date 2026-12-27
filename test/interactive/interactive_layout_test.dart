import 'dart:ui' show Rect, Size;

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

    test('章节卡宽度随面板自适应', () {
      expect(chapterCardWidth(800), 148);
      expect(chapterCardWidth(300), closeTo(126, 0.01));
      expect(chapterCardWidth(200), 110);
    });
  });
}
