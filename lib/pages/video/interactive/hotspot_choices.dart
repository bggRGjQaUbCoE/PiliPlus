import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/choice.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/skin.dart';
import 'package:flutter/material.dart';

/// 坐标热点模式（question.type == 2）：无底板透明文字 + 可选方向图标。
class InteractiveHotspotChoices extends StatelessWidget {
  const InteractiveHotspotChoices({super.key, required this.choices, required this.videoRect, required this.sourceSize, required this.onSelected, required this.fallback, this.skin});
  final List<Choice> choices;
  final Rect videoRect;
  final Size sourceSize;
  final ValueChanged<Choice> onSelected;
  final Widget fallback;
  final Skin? skin;
  static const double _minHitWidth = 44;
  static const double _minHitHeight = 44;
  static const EdgeInsets _hitPadding = EdgeInsets.symmetric(horizontal: 6, vertical: 4);

  @override
  Widget build(BuildContext context) {
    if (videoRect.isEmpty || sourceSize.isEmpty || !videoRect.isFinite || !sourceSize.width.isFinite || !sourceSize.height.isFinite ||
        choices.any((c) => c.x == null || c.y == null || !c.x!.isFinite || !c.y!.isFinite || c.x! < 0 || c.x! > sourceSize.width || c.y! < 0 || c.y! > sourceSize.height)) {
      return fallback;
    }
    final Color textColor = _visibleColor(skin?.titleTextColor) ?? Colors.white;
    final Color shadowColor = _visibleColor(skin?.titleShadowColor) ?? Colors.black87;
    final String? iconUrl = skin?.choiceImage?.trim();
    final bool hasIcon = iconUrl != null && iconUrl.isNotEmpty;
    final TextStyle style = DefaultTextStyle.of(context).style.merge(TextStyle(color: textColor, fontSize: 15, height: 1.25, shadows: <Shadow>[Shadow(color: shadowColor, offset: const Offset(0, 1), blurRadius: 1.5)]));
    final double maxTextWidth = (videoRect.width * 0.45).clamp(140.0, 420.0).clamp(0.0, videoRect.width);
    final double minHitWidth = videoRect.width < _minHitWidth ? videoRect.width : _minHitWidth;
    final double minHitHeight = videoRect.height < _minHitHeight ? videoRect.height : _minHitHeight;
    final layouts = <({Choice choice, String text, Rect rect, TextAlign align, double iconWidth, double iconHeight})>[];
    for (final choice in choices) {
      final String text = choice.option ?? choice.title ?? '选项';
      final TextPainter painter = TextPainter(text: TextSpan(text: text, style: style), textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 2, ellipsis: '...')..layout(maxWidth: maxTextWidth);
      double iconWidth = 0;
      double iconHeight = 0;
      if (hasIcon) {
        iconWidth = 28;
        iconHeight = 28;
        final double fx = choice.fuxianX ?? 0;
        final double fy = choice.fuxianY ?? 0;
        if (fx.isFinite && fx > 0) iconWidth = (videoRect.width * fx / 100).clamp(24.0, 72.0);
        if (fy.isFinite && fy > 0) iconHeight = (videoRect.height * fy / 100).clamp(24.0, 72.0);
        iconWidth = iconWidth.clamp(0.0, videoRect.width);
        iconHeight = iconHeight.clamp(0.0, videoRect.height);
      }
      final double contentWidth = iconWidth > painter.width ? iconWidth : painter.width;
      final double contentHeight = painter.height + (hasIcon ? iconHeight + 4 : 0);
      final double width = (contentWidth + _hitPadding.horizontal).clamp(minHitWidth, videoRect.width);
      final double height = (contentHeight + _hitPadding.vertical).clamp(minHitHeight, videoRect.height);
      painter.dispose();
      final double anchorX = videoRect.left + choice.x! / sourceSize.width * videoRect.width;
      final double anchorY = videoRect.bottom - choice.y! / sourceSize.height * videoRect.height;
      final int textAlign = choice.textAlign ?? 2;
      final double anchorLeft = switch (textAlign) { 1 => anchorX, 3 => anchorX - width, _ => anchorX - width / 2 };
      final double left = anchorLeft.clamp(videoRect.left, videoRect.right - width);
      final double top = (anchorY - height / 2).clamp(videoRect.top, videoRect.bottom - height);
      layouts.add((choice: choice, text: text, rect: Rect.fromLTWH(left, top, width, height), align: switch (textAlign) { 1 => TextAlign.left, 3 => TextAlign.right, _ => TextAlign.center }, iconWidth: iconWidth, iconHeight: iconHeight));
    }
    for (int i = 0; i < layouts.length; i++) {
      for (int j = i + 1; j < layouts.length; j++) {
        if (layouts[i].rect.overlaps(layouts[j].rect)) return fallback;
      }
    }
    return Stack(children: layouts.map((layout) {
      final Alignment alignment = switch (layout.align) { TextAlign.left => Alignment.centerLeft, TextAlign.right => Alignment.centerRight, _ => Alignment.center };
      final CrossAxisAlignment crossAxis = switch (layout.align) { TextAlign.left => CrossAxisAlignment.start, TextAlign.right => CrossAxisAlignment.end, _ => CrossAxisAlignment.center };
      return Positioned.fromRect(rect: layout.rect, child: Tooltip(message: layout.text, child: Material(type: MaterialType.transparency, child: InkWell(onTap: () => onSelected(layout.choice), splashColor: Colors.white24, highlightColor: Colors.white10, child: Padding(padding: _hitPadding, child: Align(alignment: alignment, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: crossAxis, children: [if (hasIcon && layout.iconWidth > 0) Image.network(iconUrl!, width: layout.iconWidth, height: layout.iconHeight, fit: BoxFit.contain, cacheWidth: 160, errorBuilder: (BuildContext context, Object error, StackTrace? stackTrace) => const SizedBox.shrink()), if (hasIcon && layout.iconWidth > 0) const SizedBox(height: 4), Text(layout.text, textAlign: layout.align, maxLines: 2, overflow: TextOverflow.ellipsis, style: style)])))))));
    }).toList());
  }

  static Color? _visibleColor(String? hex) {
    final int? value = Skin.argbToValue(hex);
    if (value == null || (value >> 24) & 0xFF == 0) return null;
    return Color(value);
  }
}