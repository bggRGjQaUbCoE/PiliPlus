import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/choice.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/question.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/skin.dart';
import 'package:PiliPlus/pages/video/interactive/hotspot_choices.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_cover.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_coordinator.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_layout.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_session.dart'
    show NodePlan;
import 'package:PiliPlus/pages/video/interactive/interactive_skin_atlas.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// 画面真实显示矩形（考虑 videoFit 造成的黑边）。
Rect _videoRect(PlPlayerController controller, Size area) {
  final int? vw = controller.width;
  final int? vh = controller.height;
  if (vw == null || vh == null || vw <= 0 || vh <= 0) {
    return Offset.zero & area;
  }
  final FittedSizes fitted = applyBoxFit(
    controller.videoFit.value.boxFit,
    Size(vw.toDouble(), vh.toDouble()),
    area,
  );
  return Alignment.center.inscribe(fitted.destination, Offset.zero & area);
}

EdgeInsets _safeOf(BuildContext context, PlPlayerController controller) {
  return controller.removeSafeArea
      ? EdgeInsets.zero
      : MediaQuery.viewPaddingOf(context);
}

/// 互动视频（Stein Gate）浮层：只消费 coordinator 的 Rx 状态。
class SteinOverlay extends StatefulWidget {
  const SteinOverlay({
    super.key,
    required this.coordinator,
    required this.plPlayerController,
  });
  final InteractiveCoordinator coordinator;
  final PlPlayerController plPlayerController;
  @override
  State<SteinOverlay> createState() => _SteinOverlayState();
}

class _SteinOverlayState extends State<SteinOverlay> {
  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final InteractiveCoordinator coordinator = widget.coordinator;
      final SteinUiState state = coordinator.uiState.value;
      final bool visible = coordinator.overlayVisible.value;
      final bool controlsVisible = widget.plPlayerController.showControls.value;
      final bool fullScreen = widget.plPlayerController.isFullScreen.value;
      if (!fullScreen && coordinator.panel.value != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!widget.plPlayerController.isFullScreen.value) {
            coordinator.closePanel(resumePlay: false);
          }
        });
      }
      final Widget? layer = coordinator.panel.value != null
          ? null
          : switch (state) {
              SteinQuestion(:final NodePlan plan) when visible =>
                _QuestionLayer(
                  coordinator: coordinator,
                  plan: plan,
                  plPlayerController: widget.plPlayerController,
                  controlsVisible: controlsVisible,
                ),
              SteinLeaf() when visible => _LeafLayer(
                coordinator: coordinator,
                plPlayerController: widget.plPlayerController,
              ),
              SteinError(:final String message) when visible => _ErrorLayer(
                coordinator: coordinator,
                message: message,
              ),
              _ => null,
            };
      // 互动层必须被播放器矩形裁切，避免选项/重播按钮溢出覆盖下方简介与弹幕栏。
      return ClipRect(
        child: Stack(clipBehavior: Clip.hardEdge, children: [?layer]),
      );
    });
  }
}

/// 页面级剧情面板浮层（挂在视频详情页最外层 Stack）。
class SteinStoryPanelLayer extends StatelessWidget {
  const SteinStoryPanelLayer({super.key, required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Obx(() {
        if (coordinator.panel.value == null)
          return const IgnorePointer(child: SizedBox.shrink());
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (bool didPop, Object? result) {
            if (!didPop) coordinator.closePanel();
          },
          child: _StoryPanelHost(coordinator: coordinator),
        );
      }),
    );
  }
}

class _StoryPanelHost extends StatelessWidget {
  const _StoryPanelHost({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.viewPaddingOf(context);
    final bool small = MediaQuery.sizeOf(context).height < 320;
    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Colors.black.withValues(alpha: 0.78),
              Colors.black.withValues(alpha: 0.94),
            ],
            stops: const <double>[0, 0.55],
          ),
        ),
        child: Column(
          children: [
            SafeArea(
              bottom: false,
              left: false,
              right: false,
              child: SizedBox(
                height: small ? 44 : 48,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    20 + safe.left,
                    0,
                    8 + safe.right,
                    0,
                  ),
                  child: Row(
                    children: [
                      const Text(
                        '进度回溯',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      _RestartButton(onTap: coordinator.restart),
                      const SizedBox(width: 4),
                      _HeaderAction(
                        icon: Icons.close_rounded,
                        tooltip: '关闭',
                        onTap: coordinator.closePanel,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(height: 1, color: Colors.white12),
            Expanded(
              child: ClipRect(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  child: _BacktrackPanel(coordinator: coordinator),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RestartButton extends StatelessWidget {
  const _RestartButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white.withValues(alpha: 0.92),
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        overlayColor: colorScheme.primary.withValues(alpha: 0.16),
      ),
      icon: const Icon(Icons.refresh_rounded, size: 18),
      label: const Text(
        '重新开始',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white.withValues(alpha: 0.92),
        minimumSize: const Size(48, 48),
      ),
      icon: Icon(icon, size: icon == Icons.close_rounded ? 22 : 20),
    );
  }
}

class _QuestionLayer extends StatelessWidget {
  const _QuestionLayer({
    required this.coordinator,
    required this.plPlayerController,
    required this.plan,
    required this.controlsVisible,
  });
  final InteractiveCoordinator coordinator;
  final PlPlayerController plPlayerController;
  final NodePlan plan;
  final bool controlsVisible;
  @override
  Widget build(BuildContext context) {
    final Question? question = plan.question;
    final List<Choice> choices = plan.visibleChoices;
    if (choices.isEmpty) return const SizedBox.shrink();
    final EdgeInsets safe = _safeOf(context, plPlayerController);
    final bool hasCountdown = question?.countdown != null;
    final bool fullScreen = plPlayerController.isFullScreen.value;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 竖屏折叠播放器高度 <120dp 时收起选项与重播，展开后自动恢复。
        if (constraints.maxHeight < kOverlayMinHeight) {
          return const SizedBox.shrink();
        }
        final Widget body = question?.isHotspotType == true
            ? _HotspotChoices(
                coordinator: coordinator,
                plan: plan,
                plPlayerController: plPlayerController,
                controlsVisible: controlsVisible,
              )
            : _BottomChoices(
                coordinator: coordinator,
                plan: plan,
                plPlayerController: plPlayerController,
                controlsVisible: controlsVisible,
              );
        // 重播按钮只在控件隐藏时显示（对齐官方）；全屏时视频顶边已含安全区，不重复叠加 safe.top。
        final double top = controlsVisible
            ? countdownChipTop(controlsVisible: true) + safe.top
            : countdownChipTop(controlsVisible: false) +
                  (fullScreen ? safe.top : 0);
        final bool panelOpen = coordinator.panel.value != null;
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            _FadeIn(duration: question?.fadeIn, child: body),
            if (!panelOpen)
              AnimatedPositioned(
                duration: kOverlayFollowDuration,
                curve: Curves.easeOut,
                top: top,
                right: 12 + safe.right,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!controlsVisible)
                      _ReplaySegmentButton(
                        onTap: coordinator.replayCurrentSegment,
                      ),
                    if (hasCountdown) ...[
                      if (!controlsVisible) const SizedBox(width: 8),
                      _CountdownChip(coordinator: coordinator),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ReplaySegmentButton extends StatelessWidget {
  const _ReplaySegmentButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '重播本段',
      child: FilledButton.tonalIcon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: 0.42),
          foregroundColor: Colors.white,
          minimumSize: const Size(68, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.compact,
        ),
        icon: const Icon(Icons.replay_rounded, size: 17),
        label: const Text(
          '重播',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}

class _CountdownChip extends StatelessWidget {
  const _CountdownChip({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Obx(() {
        final int ms = coordinator.countdownMs.value;
        final int seconds = (ms / 1000).ceil().clamp(0, 1 << 30);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.timer_outlined, size: 16),
            const SizedBox(width: 4),
            Text(seconds.toString() + 's'),
          ],
        );
      }),
    );
  }
}

Color? _skinColor(String? hex) {
  final int? v = Skin.argbToValue(hex);
  if (v == null || ((v >> 24) & 0xFF) == 0) return null;
  return Color(v);
}

class _BottomChoices extends StatelessWidget {
  const _BottomChoices({
    required this.coordinator,
    required this.plan,
    required this.plPlayerController,
    required this.controlsVisible,
  });
  final InteractiveCoordinator coordinator;
  final NodePlan plan;
  final PlPlayerController plPlayerController;
  final bool controlsVisible;
  @override
  Widget build(BuildContext context) {
    final List<Choice> choices = plan.visibleChoices;
    final Skin? skin = plan.node.edges?.skin;
    final Color normalColor =
        _skinColor(skin?.titleTextColor) ??
        _skinColor(skin?.choiceBtnStateNormalColor) ??
        Colors.white;
    final Color pressColor =
        _skinColor(skin?.choiceBtnStatePressColor) ?? normalColor;
    final Color progressColor =
        _skinColor(skin?.progressbarColor) ?? kSteinAccent;
    final EdgeInsets safe = _safeOf(context, plPlayerController);
    const double gutter = 8;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size area = Size(constraints.maxWidth, constraints.maxHeight);
        final Rect rect = _videoRect(plPlayerController, area);
        final bool landscape = rect.width > rect.height;
        final double usable = rect.width * 0.94;
        final bool shortLabels = choices.every(
          (Choice c) => (c.option ?? c.title ?? '').length <= 18,
        );
        final double colW3 = (usable - gutter * 2) / 3;
        final bool compactThree =
            choices.length == 3 &&
            rect.height < 280 &&
            shortLabels &&
            colW3 >= 92;
        final int columns = compactThree
            ? 3
            : (choices.length >= 2
                  ? choiceColumns(usableWidth: usable, gutter: gutter)
                  : 1);
        // 单选项居中限宽；多选项横屏宽屏限总宽 ≤640dp。
        final double blockWidth = choices.length == 1
            ? math.min(usable, singleChoiceMaxWidth(landscape: landscape))
            : math.min(usable, choicesBlockMaxWidth(landscape: landscape));
        final double itemWidth = columns == 1
            ? blockWidth
            : (blockWidth - gutter * (columns - 1)) / columns;
        final int? dw = plan.node.edges?.dimension?.displayWidth;
        final int? dh = plan.node.edges?.dimension?.displayHeight;
        final Size sourceSize = Size(dw?.toDouble() ?? 0, dh?.toDouble() ?? 0);
        final List<Shadow>? shadows = _titleShadows(skin, normalColor);
        final Widget buttons = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (plan.question?.isTimed == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _CountdownBar(
                  coordinator: coordinator,
                  totalMs: plan.question!.duration!,
                  color: progressColor,
                ),
              ),
            Wrap(
              spacing: gutter,
              runSpacing: gutter,
              alignment: WrapAlignment.center,
              children: [
                for (int i = 0; i < choices.length; i++)
                  SizedBox(
                    width:
                        (columns == 2 &&
                            choices.length.isOdd &&
                            i == choices.length - 1)
                        ? blockWidth
                        : itemWidth,
                    child: _ChoiceButton(
                      choice: choices[i],
                      text: choices[i].option ?? choices[i].title ?? '选项',
                      skinUrl: skin?.choiceImage,
                      videoRect: rect,
                      sourceSize: sourceSize,
                      normalColor: normalColor,
                      pressColor: pressColor,
                      shadows: shadows,
                      fontSize: compactThree ? 12.5 : 14.5,
                      contentPadding: compactThree
                          ? const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                      onTap: () => coordinator.selectChoice(choices[i]),
                    ),
                  ),
              ],
            ),
          ],
        );
        // 顶边钳制：选项块顶边不得进入顶栏（videoRect.top + 8）。
        final double estimatedHeight =
            (plan.question?.isTimed == true ? 11.0 : 0.0) +
            60.0 +
            ((choices.length - 1) ~/ columns) * (gutter + 48.0);
        final double topGuard = area.height - rect.top - 8 - estimatedHeight;
        final double bottomOffset = bottomChoicesOffset(
          areaHeight: area.height,
          videoRect: rect,
          controlsVisible: controlsVisible,
          safeBottom: safe.bottom,
          controlsGap: 12,
          maxOffset: topGuard,
        );
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: rect.left,
              width: rect.width,
              bottom: area.height - rect.bottom,
              height: math.min(rect.height * 0.38, 180),
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: <Color>[
                        Colors.black.withValues(alpha: 0.68),
                        Colors.black.withValues(alpha: 0.25),
                        Colors.transparent,
                      ],
                      stops: const <double>[0, 0.55, 1],
                    ),
                  ),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: kOverlayFollowDuration,
              curve: Curves.easeOut,
              left: rect.left + (rect.width - blockWidth) / 2,
              bottom: bottomOffset,
              width: blockWidth,
              child: buttons,
            ),
          ],
        );
      },
    );
  }
}

List<Shadow>? _titleShadows(Skin? skin, Color textColor) {
  final Color? sc = _skinColor(skin?.titleShadowColor);
  if (sc != null) {
    return <Shadow>[
      Shadow(
        color: sc,
        offset: Offset(
          (skin?.titleShadowOffsetX ?? 0) / 3,
          (skin?.titleShadowOffsetY ?? 3) / 3,
        ),
        blurRadius: (skin?.titleShadowRadius ?? 4.5) / 3,
      ),
    ];
  }
  if (textColor.computeLuminance() >= 0.5) {
    return <Shadow>[
      Shadow(
        color: Colors.black.withValues(alpha: 0.55),
        offset: const Offset(0, 1),
        blurRadius: 2,
      ),
    ];
  }
  return null;
}

class _CountdownBar extends StatelessWidget {
  const _CountdownBar({
    required this.coordinator,
    required this.totalMs,
    required this.color,
  });
  final InteractiveCoordinator coordinator;
  final int totalMs;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 3,
      child: Obx(() {
        final double frac = totalMs <= 0
            ? 0
            : (coordinator.countdownMs.value / totalMs).clamp(0.0, 1.0);
        return Stack(
          children: [
            Container(color: Colors.white24),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: frac,
                child: Container(color: color),
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _ChoiceButton extends StatefulWidget {
  const _ChoiceButton({
    required this.choice,
    required this.text,
    required this.skinUrl,
    required this.videoRect,
    required this.sourceSize,
    required this.normalColor,
    required this.pressColor,
    required this.shadows,
    required this.fontSize,
    required this.contentPadding,
    required this.onTap,
  });
  final Choice choice;
  final String text;
  final String? skinUrl;
  final Rect videoRect;
  final Size sourceSize;
  final Color normalColor;
  final Color pressColor;
  final List<Shadow>? shadows;
  final double fontSize;
  final EdgeInsets contentPadding;
  final VoidCallback onTap;
  @override
  State<_ChoiceButton> createState() => _ChoiceButtonState();
}

class _ChoiceButtonState extends State<_ChoiceButton> {
  bool _pressed = false;
  void _setPressed(bool v) {
    if (_pressed != v && mounted) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final TextStyle style = TextStyle(
      color: widget.normalColor,
      fontSize: widget.fontSize,
      height: 1.25,
      fontWeight: FontWeight.w500,
      shadows: widget.shadows,
    );
    final Widget label = Text(
      widget.text,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final String? customUrl = InteractiveSkinAtlasCache.normalizeSkinUrl(
      widget.choice.customImageUrl,
    );
    final bool hasCustom =
        customUrl != null &&
        (widget.choice.customImageWidth ?? 0) > 0 &&
        (widget.choice.customImageHeight ?? 0) > 0;
    final bool darkText = widget.normalColor.computeLuminance() < 0.45;
    Widget fallbackSurface() => Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: darkText
            ? Colors.white.withValues(alpha: 0.90)
            : Colors.black.withValues(alpha: _pressed ? 0.78 : 0.68),
        border: Border.all(
          color: darkText
              ? Colors.black87
              : (_pressed
                    ? widget.pressColor
                    : Colors.white.withValues(alpha: 0.42)),
          width: darkText ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: widget.contentPadding,
        child: Center(child: label),
      ),
    );
    Widget content;
    if (hasCustom) {
      final double scale = widget.sourceSize.width > 0
          ? widget.videoRect.width / widget.sourceSize.width
          : 1.0;
      final double w = math.min(
        (widget.choice.customImageWidth! * scale).clamp(
          44.0,
          widget.videoRect.width * 0.45,
        ),
        widget.videoRect.width,
      );
      final double h = math.min(
        (widget.choice.customImageHeight! * scale).clamp(
          44.0,
          widget.videoRect.height * 0.45,
        ),
        widget.videoRect.height,
      );
      content = SizedBox(
        width: w,
        height: h,
        child: Transform.rotate(
          angle: (widget.choice.customImageRotate ?? 0) * math.pi / 180,
          child: Image.network(
            customUrl!,
            fit: BoxFit.contain,
            errorBuilder: (
              BuildContext context,
              Object error,
              StackTrace? stackTrace,
            ) => fallbackSurface(),
          ),
        ),
      );
    } else {
      content = FutureBuilder<InteractiveSkinAtlas?>(
        future: InteractiveSkinAtlasCache.load(widget.skinUrl),
        builder:
            (
              BuildContext context,
              AsyncSnapshot<InteractiveSkinAtlas?> snapshot,
            ) {
              final InteractiveSkinAtlas? atlas = snapshot.data;
              if (atlas != null && atlas.hasVisibleSlice1) {
                return CustomPaint(
                  painter: SkinNineSlicePainter(
                    atlas: atlas,
                    slice: atlas.slice1,
                    center: atlas.center1,
                    overlay: _pressed
                        ? widget.pressColor.withValues(alpha: 0.18)
                        : null,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: widget.contentPadding,
                      child: Center(child: label),
                    ),
                  ),
                );
              }
              return fallbackSurface();
            },
      );
    }
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: Duration(milliseconds: _pressed ? 90 : 110),
      curve: Curves.easeOutCubic,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(8),
          child: content,
        ),
      ),
    );
  }
}

class _HotspotChoices extends StatelessWidget {
  const _HotspotChoices({
    required this.coordinator,
    required this.plPlayerController,
    required this.plan,
    required this.controlsVisible,
  });
  final InteractiveCoordinator coordinator;
  final PlPlayerController plPlayerController;
  final NodePlan plan;
  final bool controlsVisible;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size area = Size(constraints.maxWidth, constraints.maxHeight);
        final Rect rect = _videoRect(plPlayerController, area);
        final int? width = plan.node.edges?.dimension?.displayWidth;
        final int? height = plan.node.edges?.dimension?.displayHeight;
        return InteractiveHotspotChoices(
          choices: plan.visibleChoices,
          videoRect: rect,
          sourceSize: Size(width?.toDouble() ?? 0, height?.toDouble() ?? 0),
          skin: plan.node.edges?.skin,
          onSelected: coordinator.selectChoice,
          fallback: _BottomChoices(
            coordinator: coordinator,
            plan: plan,
            plPlayerController: plPlayerController,
            controlsVisible: controlsVisible,
          ),
        );
      },
    );
  }
}

class _BacktrackPanel extends StatefulWidget {
  const _BacktrackPanel({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  State<_BacktrackPanel> createState() => _BacktrackPanelState();
}

class _BacktrackPanelState extends State<_BacktrackPanel> {
  final ScrollController _scroll = ScrollController();
  int? _lastCount;
  int? _lastCurrent;
  InteractiveCoordinator get coordinator => widget.coordinator;
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleScroll(
    int count,
    int current,
    double viewWidth,
    double slotWidth,
  ) {
    if (_lastCount == count && _lastCurrent == current) return;
    _lastCount = count;
    _lastCurrent = current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final double contentWidth = count * slotWidth;
      double target = 0;
      if (contentWidth > viewWidth)
        target = (current * slotWidth - viewWidth * 0.62).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        );
      if ((_scroll.offset - target).abs() > 1) _scroll.jumpTo(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.viewPaddingOf(context);
    return Obx(() {
      coordinator.varsRevision.value;
      final List<InteractiveCheckpoint> list = coordinator.history.toList();
      final int current = list.length - 1;
      final bool locked = list.length > 1 && !coordinator.canBacktrack;
      final bool showHidden = coordinator.showHiddenVars.value;
      final bool hasHidden = coordinator.hasHiddenVars;
      final List<({String name, double value, bool isHidden})> vars =
          coordinator.session.varsForDisplay(includeHidden: showHidden);
      return Column(
        children: [
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '暂无可回溯的剧情节点',
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: coordinator.retry,
                          child: const Text('刷新'),
                        ),
                      ],
                    ),
                  )
                : LayoutBuilder(
                    builder:
                        (BuildContext context, BoxConstraints constraints) {
                          final double viewWidth = constraints.maxWidth;
                          final double cardWidth = (viewWidth * 0.22).clamp(
                            132.0,
                            168.0,
                          );
                          const double connector = 20;
                          final double slotWidth = cardWidth + connector;
                          _scheduleScroll(
                            list.length,
                            current,
                            viewWidth,
                            slotWidth,
                          );
                          return ListView.builder(
                            controller: _scroll,
                            scrollDirection: Axis.horizontal,
                            padding: EdgeInsets.only(
                              left: 20 + safe.left,
                              right: 20 + safe.right,
                              top: 14,
                              bottom: 10,
                            ),
                            itemExtent: slotWidth,
                            itemCount: list.length,
                            itemBuilder: (BuildContext context, int index) {
                              final InteractiveCheckpoint cp = list[index];
                              return _TimelineChapterSlot(
                                checkpoint: cp,
                                index: index,
                                isCurrent: index == current,
                                count: list.length,
                                cardWidth: cardWidth,
                                locked: locked,
                                onTap: (index == current || locked)
                                    ? null
                                    : () {
                                        coordinator.closePanel(
                                          resumePlay: false,
                                        );
                                        coordinator.backtrackTo(index);
                                      },
                              );
                            },
                          );
                        },
                  ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 20 + safe.left,
              vertical: 4,
            ),
            child: Text(
              list.length <= 1
                  ? '继续观看并做出选择后可在此回溯进度'
                  : (locked ? '当前剧情不支持进度回溯' : '点击历史节点可回溯并还原当时变量'),
              style: TextStyle(
                color: locked ? Colors.orangeAccent : Colors.white54,
                fontSize: 11,
              ),
              textAlign: TextAlign.left,
            ),
          ),
          if (vars.isNotEmpty || hasHidden)
            _VisibleVarsBar(
              vars: vars,
              hasHiddenVars: hasHidden,
              showHiddenVars: showHidden,
              onToggleHidden: coordinator.toggleShowHiddenVars,
            ),
          SizedBox(height: 8 + safe.bottom),
        ],
      );
    });
  }
}

class _VisibleVarsBar extends StatelessWidget {
  const _VisibleVarsBar({
    required this.vars,
    required this.hasHiddenVars,
    required this.showHiddenVars,
    required this.onToggleHidden,
  });
  final List<({String name, double value, bool isHidden})> vars;
  final bool hasHiddenVars;
  final bool showHiddenVars;
  final VoidCallback onToggleHidden;
  static String _fmt(double v) {
    if (!v.isFinite) return '--';
    if (v == v.roundToDouble()) return v.round().toString();
    return v
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool narrow = MediaQuery.sizeOf(context).width < 480;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 6),
            child: Icon(
              Icons.stars_rounded,
              size: 16,
              color: colorScheme.primary,
            ),
          ),
          Expanded(
            child: vars.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '暂无公开变量',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.8,
                        ),
                        fontSize: 12,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (int i = 0; i < vars.length; i++) ...[
                          if (i > 0)
                            Container(
                              width: 1,
                              height: 14,
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              color: vars[i].isHidden != vars[i - 1].isHidden
                                  ? colorScheme.outlineVariant
                                  : colorScheme.outlineVariant.withValues(
                                      alpha: 0.6,
                                    ),
                            ),
                          if (vars[i].isHidden)
                            Container(
                              margin: const EdgeInsets.only(right: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.tertiaryContainer.withValues(
                                  alpha: 0.85,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '隐',
                                style: TextStyle(
                                  color: colorScheme.onTertiaryContainer,
                                  fontSize: 9,
                                ),
                              ),
                            ),
                          Text(
                            vars[i].name,
                            style: TextStyle(
                              color: vars[i].isHidden
                                  ? colorScheme.primary
                                  : Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _fmt(vars[i].value),
                            style: TextStyle(
                              color: vars[i].isHidden
                                  ? colorScheme.primary
                                  : Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
          if (hasHiddenVars) ...[
            Container(
              width: 1,
              height: 18,
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Center(
                child: FilterChip(
                  selected: showHiddenVars,
                  onSelected: (_) => onToggleHidden(),
                  showCheckmark: false,
                  avatar: Icon(
                    showHiddenVars
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 16,
                    color: showHiddenVars
                        ? colorScheme.onPrimaryContainer
                        : Colors.white,
                  ),
                  label: Text(
                    showHiddenVars ? '已显示隐藏变量' : (narrow ? '隐藏变量' : '显示隐藏变量'),
                    style: TextStyle(
                      color: showHiddenVars
                          ? colorScheme.onPrimaryContainer
                          : Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: Colors.black.withValues(alpha: 0.72),
                  selectedColor: colorScheme.primaryContainer,
                  surfaceTintColor: Colors.transparent,
                  side: BorderSide(
                    color: showHiddenVars
                        ? colorScheme.primary.withValues(alpha: 0.8)
                        : Colors.white54,
                  ),
                  shape: const StadiumBorder(),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimelineChapterSlot extends StatelessWidget {
  const _TimelineChapterSlot({
    required this.checkpoint,
    required this.index,
    required this.isCurrent,
    required this.count,
    required this.cardWidth,
    required this.locked,
    this.onTap,
  });
  final InteractiveCheckpoint checkpoint;
  final int index;
  final bool isCurrent;
  final int count;
  final double cardWidth;
  final bool locked;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final String title =
        checkpoint.title ??
        ('第' + (checkpoint.edgeId?.toString() ?? '?') + '节');
    final Color titleColor = isCurrent ? colorScheme.onPrimary : Colors.white;
    final Widget card = Opacity(
      opacity: locked && !isCurrent ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: cardWidth,
            decoration: BoxDecoration(
              color: const Color(0xFF141922),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCurrent
                    ? colorScheme.primary
                    : colorScheme.outlineVariant.withValues(alpha: 0.6),
                width: isCurrent ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: SteinCover(
                    src: checkpoint.cover,
                    seed: checkpoint.edgeId ?? index,
                    index: index,
                  ),
                ),
                Container(
                  height: 30,
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  color: isCurrent
                      ? colorScheme.primary
                      : const Color(0xE6222328),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isCurrent)
                        Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: Icon(
                            Icons.place,
                            size: 14,
                            color: colorScheme.onPrimary,
                          ),
                        ),
                      if (locked && !isCurrent)
                        Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: Icon(
                            Icons.lock_outline,
                            size: 13,
                            color: Colors.white70,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: titleColor,
                            fontSize: 12,
                            fontWeight: isCurrent
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        card,
        if (index < count - 1)
          SizedBox(
            width: 20,
            child: Center(
              child: Container(
                width: 20,
                height: 1.5,
                color: isCurrent
                    ? colorScheme.primary.withValues(alpha: 0.85)
                    : colorScheme.outlineVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _LeafLayer extends StatelessWidget {
  const _LeafLayer({
    required this.coordinator,
    required this.plPlayerController,
  });
  final InteractiveCoordinator coordinator;
  final PlPlayerController plPlayerController;
  @override
  Widget build(BuildContext context) {
    final bool fullScreen = plPlayerController.isFullScreen.value;
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final ButtonStyle primaryStyle = FilledButton.styleFrom(
      backgroundColor: colorScheme.primaryContainer,
      foregroundColor: colorScheme.onPrimaryContainer,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      shape: const StadiumBorder(),
    );
    final ButtonStyle secondaryStyle = OutlinedButton.styleFrom(
      foregroundColor: Colors.white.withValues(alpha: 0.92),
      side: BorderSide(color: colorScheme.outlineVariant),
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      shape: const StadiumBorder(),
    );
    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '互动视频已结束',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    style: primaryStyle,
                    onPressed: () {
                      if (!fullScreen) {
                        plPlayerController.triggerFullScreen(status: true);
                      }
                      coordinator.openPanel(SteinPanel.history);
                    },
                    icon: const Icon(Icons.history, size: 18),
                    label: Text(fullScreen ? '进度回溯' : '全屏回溯'),
                  ),
                  OutlinedButton.icon(
                    style: secondaryStyle,
                    onPressed: coordinator.restart,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('重新开始'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorLayer extends StatelessWidget {
  const _ErrorLayer({required this.coordinator, required this.message});
  final InteractiveCoordinator coordinator;
  final String message;
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.45),
      child: Center(
        child: _Card(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.tonal(
                    onPressed: coordinator.retry,
                    child: const Text('重试'),
                  ),
                  OutlinedButton(
                    onPressed: () => coordinator.openPanel(SteinPanel.history),
                    child: const Text('打开剧情'),
                  ),
                ],
              ),
              if (kDebugMode) _DebugLog(coordinator: coordinator),
            ],
          ),
        ),
      ),
    );
  }
}

class _DebugLog extends StatelessWidget {
  const _DebugLog({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    final List<String> log = coordinator.session.debugLog;
    if (log.isEmpty) return const SizedBox.shrink();
    final String text = log.length > 8
        ? '...' +
              String.fromCharCode(10) +
              log.sublist(log.length - 8).join(String.fromCharCode(10))
        : log.join(String.fromCharCode(10));
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11, color: Colors.orangeAccent),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surface.withValues(alpha: 0.78),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width - 32,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: colorScheme.onSurface),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _FadeIn extends StatefulWidget {
  const _FadeIn({required this.duration, required this.child});
  final Duration? duration;
  final Widget child;
  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _ctr = AnimationController(
    vsync: this,
    duration: _duration,
  );
  Duration get _duration => (widget.duration?.inMilliseconds ?? 0) > 0
      ? widget.duration!
      : const Duration(milliseconds: 1);
  @override
  void initState() {
    super.initState();
    _ctr.forward();
  }

  @override
  void didUpdateWidget(covariant _FadeIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration ||
        !identical(oldWidget.child, widget.child)) {
      _ctr.duration = _duration;
      _ctr.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: CurvedAnimation(parent: _ctr, curve: Curves.easeOut),
    child: widget.child,
  );
}
