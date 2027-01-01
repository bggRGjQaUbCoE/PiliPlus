import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Rect, Size;

/// 互动浮层的布局参数。
///
/// 播放器控件（顶部按钮行、底部进度条+按钮行）会随 [PlPlayerController.showControls]
/// 滑入滑出，互动浮层必须跟着让位，否则会盖住控件或被控件盖住。
/// 这里的数值与 `AppBarAni`（顶部 12 内边距 + 34 按钮高）和
/// `BottomControl`（12 内边距 + 进度条 ≈ 11 + 按钮行 30）保持一致。

/// 顶部控件行（返回 / 返回主页 / 标题 / 图标）大致占用的高度。
const double kHeaderBarHeight = 58;

/// 底部控件条（进度条 + 底部按钮行，含内边距）大致占用的高度。
const double kControlsBarHeight = 58;

/// 控件显隐动画时长，与播放器 `AppBarAni` 的 100ms 保持一致。
const Duration kOverlayFollowDuration = Duration(milliseconds: 100);

/// 互动剧情主强调色（青色）。
const Color kSteinAccent = Color(0xFF00AEEC);

/// 可探索分支强调色。
const Color kSteinExplore = Color(0xFF38BDF8);

/// 剧情面板深色底（96% 不透明度），避免底层视频白字透底。
const Color kSteinPanelBg = Color(0xF50E1014);

/// 剧情面板顶栏高度（不含系统安全区）。
const double kStoryHeaderHeight = 52;

/// 进度回溯入口的左边距（与顶部返回按钮左缘对齐，含安全区左内边距）。
double backtrackEntryLeft({double safeLeft = 0}) => safeLeft + 12;

/// 进度回溯入口的顶部偏移。
///
/// 入口只在播放器控件可见时显示，并固定放在顶部控件行
/// （返回 / 返回主页 / 标题）下方，避免压住按钮与标题；
/// [safeTop] 为安全区顶部内边距。
double backtrackEntryTop({double safeTop = 0, double extraHeader = 0}) =>
    safeTop + kHeaderBarHeight + extraHeader + 6;

/// 底部选项列数：可用宽度不足两列最小宽度时退化为单列（小窗/分屏/小屏）。
int choiceColumns({
  required double usableWidth,
  double gutter = 8,
  double minItemWidth = 132,
}) => usableWidth >= minItemWidth * 2 + gutter ? 2 : 1;

/// 回溯面板章节卡宽度：竖屏与横屏/折叠屏分别自适应并限制在合理区间。
double chapterCardWidth(
  double panelWidth, {
  bool portrait = false,
  bool narrow = false,
}) {
  if (narrow) {
    return (panelWidth * 0.42).clamp(116.0, 148.0).toDouble();
  }
  if (portrait) {
    return (panelWidth * 0.44).clamp(136.0, 176.0).toDouble();
  }
  return (panelWidth * 0.24).clamp(156.0, 200.0).toDouble();
}

/// 回溯时间轴单个槽宽（卡片 + 间距），圆点位于槽宽正中与卡片对齐。
const double kChapterSlotGap = 12;
double chapterSlotWidth(double cardWidth) => cardWidth + kChapterSlotGap;

/// 分支图节点卡宽度（1:1 逻辑像素基准）。
const double kGraphNodeWidth = 148;

/// 分支图默认聚焦缩放：以 1:1 为基准；极窄小窗按视口 75% 轻微缩小。
double graphFocusScale(double viewWidth, {double nodeWidth = kGraphNodeWidth}) {
  if (viewWidth <= 0) {
    return 1.0;
  }
  return (viewWidth * 0.75 / nodeWidth).clamp(0.45, 1.0).toDouble();
}

/// 分支图当前节点水平聚焦位置：有右侧分支时偏左（0.38），否则居中（0.5）。
double graphFocusFraction({required bool hasRightBranches}) =>
    hasRightBranches ? 0.38 : 0.5;

/// 分支图最小/最大缩放。
const double kGraphMinScale = 0.45;
const double kGraphMaxScale = 2.0;

/// 倒计时浮层的顶部偏移：控件可见时下移到头部按钮行之下。
double countdownChipTop({required bool controlsVisible}) =>
    controlsVisible ? kHeaderBarHeight : 12;

/// 底部选项的 bottom 偏移。
///
/// 基准位置是视频画面底边之上 [fraction] 比例处；播放控件可见时再上移
/// [kControlsBarHeight]（以及缓冲 [controlsGap]），让选项停在进度条上方
/// （官方行为：选项随控件显隐移动）。[safeBottom] 为底部安全区。
double bottomChoicesOffset({
  required double areaHeight,
  required Rect videoRect,
  required bool controlsVisible,
  double fraction = 0.045,
  double safeBottom = 0,
  double controlsGap = 0,
}) {
  final double base =
      areaHeight - videoRect.bottom + videoRect.height * fraction;
  final double controlsOffset = controlsVisible
      ? kControlsBarHeight + controlsGap
      : 0;
  return base + controlsOffset + safeBottom;
}

/// 回溯时间轴内容总宽度（含左右 12dp 内边距）。
double chapterTimelineWidth(double cardWidth, int count) =>
    count * chapterSlotWidth(cardWidth) + 24;

/// 分支图当前节点在视口内的焦点坐标。
Offset graphFocusPoint(Size viewSize, {required bool hasRightBranches}) =>
    Offset(
      viewSize.width * graphFocusFraction(hasRightBranches: hasRightBranches),
      viewSize.height * 0.5,
    );

/// 分支图「适应全图」缩放（四周留白 24dp，限制在 0.45~1.0）。
double graphFitScale(Size viewSize, Size contentSize, {double padding = 24}) {
  if (viewSize.isEmpty || contentSize.isEmpty) {
    return 1.0;
  }
  final double scale = math.min(
    (viewSize.width - padding * 2) / contentSize.width,
    (viewSize.height - padding * 2) / contentSize.height,
  );
  return scale.clamp(kGraphMinScale, 1.0).toDouble();
}