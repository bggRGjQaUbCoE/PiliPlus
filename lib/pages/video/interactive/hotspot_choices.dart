import 'dart:math' as math;

import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/choice.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/skin.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_skin_atlas.dart';
import 'package:flutter/material.dart';

/// 坐标热点模式（question.type == 2）：Slice3 圆环 + Slice2 气泡，透明图集回退纯文字。
class InteractiveHotspotChoices extends StatelessWidget {
  const InteractiveHotspotChoices({
    super.key,
    required this.choices,
    required this.videoRect,
    required this.sourceSize,
    required this.onSelected,
    required this.fallback,
    this.skin,
  });
  final List<Choice> choices;
  final Rect videoRect;
  final Size sourceSize;
  final ValueChanged<Choice> onSelected;
  final Widget fallback;
  final Skin? skin;
  static const double _minHit = 44;

  bool _validCoords() {
    if (videoRect.isEmpty ||
        sourceSize.isEmpty ||
        !videoRect.isFinite ||
        !sourceSize.width.isFinite ||
        !sourceSize.height.isFinite)
      return false;
    return choices.every(
      (Choice c) =>
          c.x != null &&
          c.y != null &&
          c.x!.isFinite &&
          c.y!.isFinite &&
          c.x! >= 0 &&
          c.x! <= sourceSize.width &&
          c.y! >= 0 &&
          c.y! <= sourceSize.height,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_validCoords()) return fallback;
    return FutureBuilder<InteractiveSkinAtlas?>(
      future: InteractiveSkinAtlasCache.load(skin?.choiceImage),
      builder:
          (
            BuildContext context,
            AsyncSnapshot<InteractiveSkinAtlas?> snapshot,
          ) {
            final InteractiveSkinAtlas? atlas = snapshot.data;
            final bool textured =
                atlas != null &&
                (atlas.hasVisibleSlice2 || atlas.hasVisibleSlice3);
            return textured
                ? _buildTextured(context, atlas)
                : _buildTextOnly(context);
          },
    );
  }

  Color _textColor() => _visibleColor(skin?.titleTextColor) ?? Colors.white;
  Color? _shadowColor() {
    final Color? parsed = _visibleColor(skin?.titleShadowColor);
    if (parsed != null) return parsed;
    if (skin?.titleShadowColor != null) return null;
    return Colors.black87;
  }

  TextStyle _style(BuildContext context) {
    final Color? shadow = _shadowColor();
    return DefaultTextStyle.of(context).style.merge(
      TextStyle(
        color: _textColor(),
        fontSize: 15,
        height: 1.25,
        shadows: shadow == null
            ? null
            : <Shadow>[
                Shadow(
                  color: shadow,
                  offset: const Offset(0, 1),
                  blurRadius: 1.5,
                ),
              ],
      ),
    );
  }

  Widget _buildTextOnly(BuildContext context) {
    final TextStyle style = _style(context);
    final double maxTextWidth = (videoRect.width * 0.45)
        .clamp(140.0, 420.0)
        .clamp(0.0, videoRect.width);
    final double minHit = math.min(
      _minHit,
      math.min(videoRect.width, videoRect.height),
    );
    final layouts =
        <({Choice choice, String text, Rect rect, TextAlign align})>[];
    for (final Choice choice in choices) {
      final String text = choice.option ?? choice.title ?? '选项';
      final TextPainter painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 2,
        ellipsis: '...',
      )..layout(maxWidth: maxTextWidth);
      final double width = (painter.width + 12).clamp(minHit, videoRect.width);
      final double height = (painter.height + 8).clamp(
        minHit,
        videoRect.height,
      );
      painter.dispose();
      final double anchorX =
          videoRect.left + choice.x! / sourceSize.width * videoRect.width;
      final double anchorY =
          videoRect.bottom - choice.y! / sourceSize.height * videoRect.height;
      final int align = choice.textAlign ?? 2;
      final double left = (switch (align) {
        1 => anchorX,
        3 => anchorX - width,
        _ => anchorX - width / 2,
      }).clamp(videoRect.left, videoRect.right - width);
      final double top = (anchorY - height / 2).clamp(
        videoRect.top,
        videoRect.bottom - height,
      );
      layouts.add((
        choice: choice,
        text: text,
        rect: Rect.fromLTWH(left, top, width, height),
        align: switch (align) {
          1 => TextAlign.left,
          3 => TextAlign.right,
          _ => TextAlign.center,
        },
      ));
    }
    if (_overlap(layouts.map((e) => e.rect).toList())) return fallback;
    return Stack(
      children: [
        for (final l in layouts)
          Positioned.fromRect(
            rect: l.rect,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => onSelected(l.choice),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Align(
                    alignment: switch (l.align) {
                      TextAlign.left => Alignment.centerLeft,
                      TextAlign.right => Alignment.centerRight,
                      _ => Alignment.center,
                    },
                    child: Text(
                      l.text,
                      textAlign: l.align,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTextured(BuildContext context, InteractiveSkinAtlas atlas) {
    final TextStyle style = _style(context);
    final double maxTextWidth = (videoRect.width * 0.45)
        .clamp(120.0, 360.0)
        .clamp(0.0, videoRect.width);
    final layouts =
        <
          ({
            Choice choice,
            String text,
            Rect ring,
            Rect bubble,
            Rect hit,
            TextAlign align,
          })
        >[];
    for (final Choice choice in choices) {
      final String text = choice.option ?? choice.title ?? '选项';
      final TextPainter painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 2,
        ellipsis: '...',
      )..layout(maxWidth: maxTextWidth);
      final double anchorX =
          videoRect.left + choice.x! / sourceSize.width * videoRect.width;
      final double anchorY =
          videoRect.bottom - choice.y! / sourceSize.height * videoRect.height;
      double ringSize = 32;
      if (choice.fuxianX != null && choice.fuxianX! > 0)
        ringSize = (videoRect.width * choice.fuxianX! / 100).clamp(24.0, 48.0);
      if (choice.fuxianY != null && choice.fuxianY! > 0)
        ringSize = math.max(
          ringSize,
          (videoRect.height * choice.fuxianY! / 100).clamp(24.0, 48.0),
        );
      ringSize = math.min(
        ringSize,
        math.min(videoRect.width, videoRect.height),
      );
      final double bw = (painter.width + 28).clamp(44.0, videoRect.width);
      final double bh = (painter.height + 16).clamp(44.0, videoRect.height);
      painter.dispose();
      final int align = choice.textAlign ?? 2;
      double bx;
      double by;
      if (align == 1) {
        bx = anchorX + ringSize / 2 + 4;
        by = anchorY - bh / 2;
      } else if (align == 3) {
        bx = anchorX - ringSize / 2 - 4 - bw;
        by = anchorY - bh / 2;
      } else {
        bx = anchorX - bw / 2;
        by = anchorY + ringSize / 2 + 4;
        if (by + bh > videoRect.bottom) by = anchorY - ringSize / 2 - 4 - bh;
      }
      bx = bx.clamp(
        videoRect.left,
        math.max(videoRect.left, videoRect.right - bw),
      );
      by = by.clamp(
        videoRect.top,
        math.max(videoRect.top, videoRect.bottom - bh),
      );
      final Rect ring = Rect.fromCenter(
        center: Offset(anchorX, anchorY),
        width: ringSize,
        height: ringSize,
      );
      final Rect bubble = Rect.fromLTWH(bx, by, bw, bh);
      Rect hit = ring.expandToInclude(bubble);
      if (hit.width < _minHit)
        hit = Rect.fromCenter(
          center: hit.center,
          width: _minHit,
          height: hit.height,
        );
      if (hit.height < _minHit)
        hit = Rect.fromCenter(
          center: hit.center,
          width: hit.width,
          height: _minHit,
        );
      layouts.add((
        choice: choice,
        text: text,
        ring: ring,
        bubble: bubble,
        hit: hit,
        align: switch (align) {
          1 => TextAlign.left,
          3 => TextAlign.right,
          _ => TextAlign.center,
        },
      ));
    }
    if (_overlap(layouts.map((e) => e.hit).toList(), ratio: 0.25))
      return fallback;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final l in layouts) ...[
          // 圆环独立画在锚点，呼吸动画只作用于环本身，不参与文字排布。
          if (atlas.hasVisibleSlice3)
            Positioned.fromRect(
              rect: l.ring,
              child: IgnorePointer(
                child: _BreathingRing(atlas: atlas, slice: atlas.slice3),
              ),
            ),
          // 气泡底板：9-patch 拉伸，文字与底板同框。
          if (atlas.hasVisibleSlice2)
            Positioned.fromRect(
              rect: l.bubble,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: SkinNineSlicePainter(
                    atlas: atlas,
                    slice: atlas.slice2,
                    center: atlas.center2,
                  ),
                ),
              ),
            ),
          // 文字画在气泡内（带内边距居中），与圆环锚点分离不重叠。
          Positioned.fromRect(
            rect: l.bubble,
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Center(
                  child: Text(
                    l.text,
                    textAlign: l.align,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ),
            ),
          ),
          // 点击热区：透明 InkWell，不绘制任何内容。
          Positioned.fromRect(
            rect: l.hit,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => onSelected(l.choice),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ],
    );
  }

  bool _overlap(List<Rect> rects, {double ratio = 0}) {
    if (ratio <= 0) {
      for (int i = 0; i < rects.length; i++) {
        for (int j = i + 1; j < rects.length; j++) {
          if (rects[i].overlaps(rects[j])) return true;
        }
      }
      return false;
    }
    for (int i = 0; i < rects.length; i++) {
      for (int j = i + 1; j < rects.length; j++) {
        final Rect inter = rects[i].intersect(rects[j]);
        if (inter.width <= 0 || inter.height <= 0) continue;
        final double smaller = math.min(
          rects[i].width * rects[i].height,
          rects[j].width * rects[j].height,
        );
        if (smaller > 0 && inter.width * inter.height / smaller > ratio)
          return true;
      }
    }
    return false;
  }

  static Color? _visibleColor(String? hex) {
    final int? value = Skin.argbToValue(hex);
    if (value == null || (value >> 24) & 0xFF == 0) return null;
    return Color(value);
  }
}

/// 热点锚点呼吸圆环：仅对 Slice3 做轻微缩放呼吸，不改变排布。
class _BreathingRing extends StatefulWidget {
  const _BreathingRing({required this.atlas, required this.slice});
  final InteractiveSkinAtlas atlas;
  final Rect slice;
  @override
  State<_BreathingRing> createState() => _BreathingRingState();
}

class _BreathingRingState extends State<_BreathingRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctr = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat(reverse: true);
  @override
  void dispose() {
    _ctr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween<double>(
        begin: 1.0,
        end: 1.08,
      ).animate(CurvedAnimation(parent: _ctr, curve: Curves.easeInOut)),
      child: CustomPaint(
        painter: SkinSlicePainter(atlas: widget.atlas, slice: widget.slice),
      ),
    );
  }
}
