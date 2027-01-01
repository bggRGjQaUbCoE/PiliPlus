import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/choice.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/question.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/skin.dart';
import 'package:PiliPlus/pages/video/interactive/hotspot_choices.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_cover.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_coordinator.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_layout.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_session.dart' show NodePlan;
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
  final FittedSizes fitted = applyBoxFit(controller.videoFit.value.boxFit, Size(vw.toDouble(), vh.toDouble()), area);
  return Alignment.center.inscribe(fitted.destination, Offset.zero & area);
}

EdgeInsets _safeOf(BuildContext context, PlPlayerController controller) {
  return controller.removeSafeArea ? EdgeInsets.zero : MediaQuery.viewPaddingOf(context);
}

/// 互动视频（Stein Gate）浮层：只消费 coordinator 的 Rx 状态。
class SteinOverlay extends StatefulWidget {
  const SteinOverlay({super.key, required this.coordinator, required this.plPlayerController});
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
      final Widget? layer = switch (state) {
        SteinQuestion(:final NodePlan plan) when visible => _QuestionLayer(coordinator: coordinator, plan: plan, plPlayerController: widget.plPlayerController, controlsVisible: controlsVisible),
        SteinLeaf() when visible => _LeafLayer(coordinator: coordinator),
        SteinError(:final String message) when visible => _ErrorLayer(coordinator: coordinator, message: message),
        _ => null,
      };
      return Stack(clipBehavior: Clip.none, children: [ ?layer ]);
    });
  }
}

/// 页面级剧情面板浮层（挂在视频详情页最外层 Stack）。
class SteinStoryPanelLayer extends StatelessWidget {
  const SteinStoryPanelLayer({super.key, required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    return Positioned.fill(child: Obx(() {
      if (coordinator.panel.value == null) return const IgnorePointer(child: SizedBox.shrink());
      return PopScope(canPop: false, onPopInvokedWithResult: (bool didPop, Object? result) { if (!didPop) coordinator.closePanel(); }, child: _StoryPanelHost(coordinator: coordinator));
    }));
  }
}

class _StoryPanelHost extends StatelessWidget {
  const _StoryPanelHost({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.viewPaddingOf(context);
    return Material(color: kSteinPanelBg, child: Obx(() {
      final bool small = MediaQuery.sizeOf(context).height < 320;
      return Column(children: [
        SafeArea(bottom: false, left: false, right: false, child: SizedBox(height: small ? 44 : kStoryHeaderHeight, child: Padding(padding: EdgeInsets.fromLTRB(12 + safe.left, 0, 4 + safe.right, 0), child: Row(children: [
          const Icon(Icons.history, size: 19, color: kSteinAccent),
          const SizedBox(width: 6),
          const Text('进度回溯', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
          const Spacer(),
          _HeaderAction(icon: Icons.replay, tooltip: '重新开始', onTap: coordinator.restart),
          const SizedBox(width: 4),
          _HeaderAction(icon: Icons.close, tooltip: '关闭', onTap: coordinator.closePanel),
        ])))),
        Container(height: 1, color: Colors.white12),
        Expanded(child: ClipRect(child: Listener(behavior: HitTestBehavior.opaque, child: _BacktrackPanel(coordinator: coordinator)))),
      ]);
    }));
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Tooltip(message: tooltip, child: Material(color: Colors.transparent, child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(24), child: SizedBox(width: 48, height: 48, child: Icon(icon, color: Colors.white, size: icon == Icons.close ? 22 : 20)))));
  }
}

class _QuestionLayer extends StatelessWidget {
  const _QuestionLayer({required this.coordinator, required this.plPlayerController, required this.plan, required this.controlsVisible});
  final InteractiveCoordinator coordinator;
  final PlPlayerController plPlayerController;
  final NodePlan plan;
  final bool controlsVisible;
  @override
  Widget build(BuildContext context) {
    final Question? question = plan.question;
    final List<Choice> choices = plan.visibleChoices;
    if (choices.isEmpty) return const SizedBox.shrink();
    final Widget body = question?.isHotspotType == true ? _HotspotChoices(coordinator: coordinator, plan: plan, plPlayerController: plPlayerController, controlsVisible: controlsVisible) : _BottomChoices(coordinator: coordinator, plan: plan, plPlayerController: plPlayerController, controlsVisible: controlsVisible);
    final EdgeInsets safe = _safeOf(context, plPlayerController);
    final bool hasCountdown = question?.countdown != null;
    return Stack(clipBehavior: Clip.none, children: [
      _FadeIn(duration: question?.fadeIn, child: body),
      AnimatedPositioned(duration: kOverlayFollowDuration, curve: Curves.easeOut, top: countdownChipTop(controlsVisible: controlsVisible) + safe.top, right: 12 + safe.right, child: Row(mainAxisSize: MainAxisSize.min, children: [
        _ReplaySegmentButton(onTap: coordinator.replayCurrentSegment),
        if (hasCountdown) ...[
          const SizedBox(width: 8),
          _CountdownChip(coordinator: coordinator),
        ],
      ])),
    ]);
  }
}

class _ReplaySegmentButton extends StatelessWidget {
  const _ReplaySegmentButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '重播本段',
      child: Material(
        color: Colors.black.withValues(alpha: 0.56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 68, minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.replay, size: 17, color: Colors.white), const SizedBox(width: 4), const Text('重播', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500))]),
            ),
          ),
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
    return _Card(child: Obx(() {
      final int ms = coordinator.countdownMs.value;
      final int seconds = (ms / 1000).ceil().clamp(0, 1 << 30);
      return Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.timer_outlined, size: 16), const SizedBox(width: 4), Text(seconds.toString() + 's')]);
    }));
  }
}

class _ScoreboardHud extends StatelessWidget {
  const _ScoreboardHud({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    return Obx(() {
      coordinator.varsRevision.value;
      final List<({String label, String value, double raw})> vars = coordinator.visibleVars;
      if (vars.isEmpty) return const SizedBox.shrink();
      final List<({String label, String value, double raw})> shown = vars.take(3).toList();
      final int rest = vars.length - shown.length;
      return GestureDetector(onTap: () => coordinator.openPanel(SteinPanel.history), child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.56), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)), child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (int i = 0; i < shown.length; i++) ...[
          if (i > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Container(width: 1, height: 12, color: Colors.white24)),
          Text(shown[i].label, style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11)),
          const SizedBox(width: 4),
          Text(shown[i].value, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
        if (rest > 0) Padding(padding: const EdgeInsets.only(left: 8), child: Text('+' + rest.toString(), style: const TextStyle(color: kSteinAccent, fontSize: 11, fontWeight: FontWeight.w600))),
      ])));
    });
  }
}

Color? _skinColor(String? hex) {
  final int? v = Skin.argbToValue(hex);
  if (v == null || ((v >> 24) & 0xFF) == 0) return null;
  return Color(v);
}

class _BottomChoices extends StatelessWidget {
  const _BottomChoices({required this.coordinator, required this.plan, required this.plPlayerController, required this.controlsVisible});
  final InteractiveCoordinator coordinator;
  final NodePlan plan;
  final PlPlayerController plPlayerController;
  final bool controlsVisible;
  @override
  Widget build(BuildContext context) {
    final List<Choice> choices = plan.visibleChoices;
    final Skin? skin = plan.node.edges?.skin;
    final Color normalColor = _skinColor(skin?.choiceBtnStateNormalColor) ?? Colors.white;
    final Color pressColor = _skinColor(skin?.choiceBtnStatePressColor) ?? kSteinAccent;
    final Color progressColor = _skinColor(skin?.progressbarColor) ?? kSteinAccent;
    final EdgeInsets safe = _safeOf(context, plPlayerController);
    const double gutter = 8;
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final Size area = Size(constraints.maxWidth, constraints.maxHeight);
      final Rect rect = _videoRect(plPlayerController, area);
      final double usable = rect.width * 0.94;
      final bool shortLabels = choices.every((Choice c) => (c.option ?? c.title ?? '').length <= 12);
      final bool compactThree = choices.length == 3 && rect.height < 260 && shortLabels;
      final int columns = compactThree ? 3 : (choices.length >= 2 ? choiceColumns(usableWidth: usable, gutter: gutter) : 1);
      final double itemWidth = columns == 1 ? usable : (usable - gutter * (columns - 1)) / columns;
      return Stack(clipBehavior: Clip.none, children: [
        AnimatedPositioned(duration: kOverlayFollowDuration, curve: Curves.easeOut, left: rect.left + (rect.width - usable) / 2, bottom: bottomChoicesOffset(areaHeight: area.height, videoRect: rect, controlsVisible: controlsVisible, safeBottom: safe.bottom, controlsGap: 12), width: usable, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (plan.question?.isTimed == true) Padding(padding: const EdgeInsets.only(bottom: 8), child: _CountdownBar(coordinator: coordinator, totalMs: plan.question!.duration!, color: progressColor)),
          Wrap(spacing: gutter, runSpacing: gutter, children: [for (int i = 0; i < choices.length; i++) SizedBox(width: (columns == 2 && choices.length.isOdd && i == choices.length - 1) ? usable : itemWidth, child: _ChoiceButton(text: choices[i].option ?? choices[i].title ?? '选项', normalColor: normalColor, pressColor: pressColor, onTap: () => coordinator.selectChoice(choices[i]))) ]),
        ])),
      ]);
    });
  }
}

class _CountdownBar extends StatelessWidget {
  const _CountdownBar({required this.coordinator, required this.totalMs, required this.color});
  final InteractiveCoordinator coordinator;
  final int totalMs;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return SizedBox(height: 3, child: Obx(() {
      final double frac = totalMs <= 0 ? 0 : (coordinator.countdownMs.value / totalMs).clamp(0.0, 1.0);
      return Stack(children: [Container(color: Colors.white24), Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: frac, child: Container(color: color)))]);
    }));
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({required this.text, required this.onTap, required this.normalColor, required this.pressColor});
  final String text;
  final VoidCallback onTap;
  final Color normalColor;
  final Color pressColor;
  @override
  Widget build(BuildContext context) {
    final bool darkText = normalColor.computeLuminance() < 0.5;
    final Color bg = darkText ? Colors.white.withValues(alpha: 0.86) : Colors.black.withValues(alpha: 0.68);
    final Color border = darkText ? Colors.white.withValues(alpha: 0.6) : Colors.white.withValues(alpha: 0.42);
    return Material(color: bg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: border, width: 1)), clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap, splashColor: pressColor.withValues(alpha: 0.35), highlightColor: pressColor.withValues(alpha: 0.22), child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: Center(child: Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: normalColor, fontSize: 14.5, height: 1.25, fontWeight: FontWeight.w500)))))));
  }
}

class _HotspotChoices extends StatelessWidget {
  const _HotspotChoices({required this.coordinator, required this.plPlayerController, required this.plan, required this.controlsVisible});
  final InteractiveCoordinator coordinator;
  final PlPlayerController plPlayerController;
  final NodePlan plan;
  final bool controlsVisible;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final Size area = Size(constraints.maxWidth, constraints.maxHeight);
      final Rect rect = _videoRect(plPlayerController, area);
      final int? width = plan.node.edges?.dimension?.displayWidth;
      final int? height = plan.node.edges?.dimension?.displayHeight;
      return InteractiveHotspotChoices(choices: plan.visibleChoices, videoRect: rect, sourceSize: Size(width?.toDouble() ?? 0, height?.toDouble() ?? 0), skin: plan.node.edges?.skin, onSelected: coordinator.selectChoice, fallback: _BottomChoices(coordinator: coordinator, plan: plan, plPlayerController: plPlayerController, controlsVisible: controlsVisible));
    });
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
  void dispose() { _scroll.dispose(); super.dispose(); }
  void _scheduleScroll(int count, int current, double viewWidth, double slotWidth) {
    if (_lastCount == count && _lastCurrent == current) return;
    _lastCount = count;
    _lastCurrent = current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final double contentWidth = count * slotWidth;
      double target = 0;
      if (contentWidth >= viewWidth) {
        target = (current * slotWidth - viewWidth * 0.55).clamp(0.0, _scroll.position.maxScrollExtent);
      }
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
      final List<({String name, double value})> vars = coordinator.session.visibleVars;
      return Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: Row(children: [const Spacer(), Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0x2400AEEC), borderRadius: BorderRadius.circular(12)), child: Text(list.isEmpty ? '第 0 / 0 节' : '第 ' + (current + 1).toString() + ' / ' + list.length.toString() + ' 节', style: const TextStyle(color: kSteinAccent, fontSize: 12, fontWeight: FontWeight.w600)))])),
        Expanded(child: list.isEmpty ? const Center(child: Text('暂无回溯记录', style: TextStyle(color: Colors.white70))) : LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
          final double viewWidth = constraints.maxWidth;
          final bool landscape = viewWidth > constraints.maxHeight;
          final bool narrow = viewWidth < 340;
          final double cardWidth = chapterCardWidth(viewWidth, portrait: !landscape, narrow: narrow);
          final double slotWidth = chapterSlotWidth(cardWidth);
          final double sidePad = math.max(12.0, (viewWidth - list.length * slotWidth) / 2);
          _scheduleScroll(list.length, current, viewWidth, slotWidth);
          return ListView.builder(controller: _scroll, scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: sidePad), itemExtent: slotWidth, itemCount: list.length, itemBuilder: (BuildContext context, int index) {
            final InteractiveCheckpoint cp = list[index];
            return _TimelineChapterSlot(checkpoint: cp, index: index, isCurrent: index == current, reached: index <= current, count: list.length, cardWidth: cardWidth, locked: locked, onTap: (index == current || locked) ? null : () { coordinator.closePanel(resumePlay: false); coordinator.backtrackTo(index); });
          });
        })),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: Text(locked ? '当前章节已锁定，暂不支持回溯' : '提示：点击任意历史章节可回溯至此节点并还原当时变量状态', style: TextStyle(color: locked ? Colors.orangeAccent : Colors.white54, fontSize: 11), textAlign: TextAlign.center)),
        if (vars.isNotEmpty) _VisibleVarsBar(vars: vars),
        SizedBox(height: 8 + safe.bottom),
      ]);
    });
  }
}

class _VisibleVarsBar extends StatelessWidget {
  const _VisibleVarsBar({required this.vars});
  final List<({String name, double value})> vars;
  static String _fmt(double v) {
    if (!v.isFinite) return '--';
    if (v == v.roundToDouble()) return v.round().toString();
    return v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }
  @override
  Widget build(BuildContext context) {
    return SizedBox(height: 36, child: Row(children: [
      Padding(padding: const EdgeInsets.only(left: 12, right: 6), child: const Icon(Icons.stars_rounded, size: 16, color: kSteinAccent)),
      Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (int i = 0; i < vars.length; i++) ...[if (i > 0) Container(width: 1, height: 14, margin: const EdgeInsets.symmetric(horizontal: 8), color: Colors.white24), Text(vars[i].name, style: const TextStyle(color: Colors.white70, fontSize: 12)), const SizedBox(width: 4), Text(_fmt(vars[i].value), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600))]]))),
    ]));
  }
}

class _TimelineChapterSlot extends StatelessWidget {
  const _TimelineChapterSlot({required this.checkpoint, required this.index, required this.isCurrent, required this.reached, required this.count, required this.cardWidth, required this.locked, this.onTap});
  final InteractiveCheckpoint checkpoint;
  final int index;
  final bool isCurrent;
  final bool reached;
  final int count;
  final double cardWidth;
  final bool locked;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final Color lineColor = reached ? const Color(0x7300AEEC) : Colors.white24;
    final Widget track = SizedBox(width: cardWidth, height: 28, child: Row(children: [
      Expanded(child: Container(height: 2, color: index > 0 ? lineColor : Colors.transparent)),
      Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: isCurrent ? kSteinAccent : const Color(0x3300AEEC), border: Border.all(color: kSteinAccent, width: 1.5), boxShadow: isCurrent ? <BoxShadow>[BoxShadow(color: const Color(0x4000AEEC), blurRadius: 0, spreadRadius: 3)] : null), child: Icon(isCurrent ? Icons.place : Icons.check, size: isCurrent ? 14 : 13, color: Colors.white)),
      Expanded(child: Container(height: 2, color: index < count - 1 ? lineColor : Colors.transparent)),
    ]));
    final String title = checkpoint.title ?? ('第' + (checkpoint.edgeId?.toString() ?? '?') + '节');
    final Widget card = Container(width: cardWidth, decoration: BoxDecoration(color: const Color(0xFF141922), borderRadius: BorderRadius.circular(8), border: Border.all(color: isCurrent ? kSteinAccent : Colors.white24, width: isCurrent ? 2 : 1)), clipBehavior: Clip.antiAlias, child: Column(mainAxisSize: MainAxisSize.min, children: [
      AspectRatio(aspectRatio: 16 / 9, child: SteinCover(src: checkpoint.cover, seed: checkpoint.edgeId ?? index, index: index)),
      Container(width: double.infinity, constraints: const BoxConstraints(minHeight: 32), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5), color: isCurrent ? kSteinAccent : Colors.white.withValues(alpha: 0.06), child: Row(mainAxisSize: MainAxisSize.min, children: [if (isCurrent) const Padding(padding: EdgeInsets.only(right: 3), child: Icon(Icons.place, size: 14, color: Colors.white)), if (locked && !isCurrent) const Padding(padding: EdgeInsets.only(right: 3), child: Icon(Icons.lock_outline, size: 13, color: Colors.white54)), Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: isCurrent ? Colors.white : (locked ? Colors.white54 : Colors.white70), fontSize: 12, fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500, height: 1.2)))])),
    ]));
    return Center(child: SizedBox(width: cardWidth, child: Column(mainAxisSize: MainAxisSize.min, children: [Opacity(opacity: locked && !isCurrent ? 0.55 : 1, child: Material(color: Colors.transparent, child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(8), child: card))), const SizedBox(height: 10), track])));
  }
}

class _LeafLayer extends StatelessWidget {
  const _LeafLayer({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.55),
      child: Center(
        child: _Card(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('互动视频已结束', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Wrap(spacing: 10, alignment: WrapAlignment.center, children: [
              FilledButton.tonal(onPressed: coordinator.restart, child: const Text('重新开始')),
              OutlinedButton(onPressed: () => coordinator.openPanel(SteinPanel.history), child: const Text('进度回溯')),
            ]),
          ]),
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
    return Container(color: Colors.black.withValues(alpha: 0.45), child: Center(child: _Card(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(message, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center), const SizedBox(height: 10), Wrap(spacing: 10, alignment: WrapAlignment.center, children: [FilledButton.tonal(onPressed: coordinator.retry, child: const Text('重试')), OutlinedButton(onPressed: () => coordinator.openPanel(SteinPanel.history), child: const Text('打开剧情'))]), if (kDebugMode) _DebugLog(coordinator: coordinator)]))));
  }
}

class _DebugLog extends StatelessWidget {
  const _DebugLog({required this.coordinator});
  final InteractiveCoordinator coordinator;
  @override
  Widget build(BuildContext context) {
    final List<String> log = coordinator.session.debugLog;
    if (log.isEmpty) return const SizedBox.shrink();
    final String text = log.length > 8 ? '...' + String.fromCharCode(10) + log.sublist(log.length - 8).join(String.fromCharCode(10)) : log.join(String.fromCharCode(10));
    return Padding(padding: const EdgeInsets.only(top: 8), child: Text(text, style: const TextStyle(fontSize: 11, color: Colors.orangeAccent)));
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Material(color: colorScheme.surface.withValues(alpha: 0.78), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))), clipBehavior: Clip.antiAlias, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 32), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: DefaultTextStyle.merge(style: TextStyle(color: colorScheme.onSurface), child: child))));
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
  late final AnimationController _ctr = AnimationController(vsync: this, duration: _duration);
  Duration get _duration => (widget.duration?.inMilliseconds ?? 0) > 0 ? widget.duration! : const Duration(milliseconds: 1);
  @override
  void initState() { super.initState(); _ctr.forward(); }
  @override
  void didUpdateWidget(covariant _FadeIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration || !identical(oldWidget.child, widget.child)) {
      _ctr.duration = _duration;
      _ctr.forward(from: 0);
    }
  }
  @override
  void dispose() { _ctr.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => FadeTransition(opacity: CurvedAnimation(parent: _ctr, curve: Curves.easeOut), child: widget.child);
}
