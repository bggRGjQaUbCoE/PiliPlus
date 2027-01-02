import 'package:flutter/material.dart';

/// 互动视频节点封面：真实封面优先；加载中 / 为空 / 404 时回退确定性渐变占位。
const List<List<Color>> kSteinCoverPalettes = <List<Color>>[
  <Color>[Color(0xFF1E2A44), Color(0xFF0E1624)],
  <Color>[Color(0xFF2B2140), Color(0xFF141B33)],
  <Color>[Color(0xFF17323A), Color(0xFF0D2220)],
  <Color>[Color(0xFF33281B), Color(0xFF1D1A18)],
  <Color>[Color(0xFF3A1F2E), Color(0xFF23162B)],
  <Color>[Color(0xFF1C2C42), Color(0xFF252A38)],
];

/// 稳定哈希到 6 组色板（负数 / null 也安全）。
int steinCoverPaletteIndex(int? seed) {
  final int s = seed ?? 0;
  return s.abs() % kSteinCoverPalettes.length;
}

/// 渐变占位封面（含左下序号水印与右上微弱分支装饰）。
class SteinGradientCover extends StatelessWidget {
  const SteinGradientCover({
    super.key,
    this.seed,
    this.index,
    this.width,
    this.height,
    this.borderRadius = BorderRadius.zero,
    this.showBranchIcon = true,
    this.showWatermark = true,
  });

  final int? seed;
  final int? index;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final bool showBranchIcon;
  final bool showWatermark;

  @override
  Widget build(BuildContext context) {
    final List<Color> palette =
        kSteinCoverPalettes[steinCoverPaletteIndex(seed ?? index)];
    final String? label = index == null
        ? null
        : '#' + (index! + 1).toString().padLeft(2, '0');
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showBranchIcon)
            Positioned(
              right: 6,
              top: 6,
              child: Icon(
                Icons.account_tree_outlined,
                size: 16,
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
          if (label != null && showWatermark)
            Positioned(
              left: 6,
              bottom: 4,
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 共享节点封面：真实封面失败（含 404）时无缝退回渐变占位。
class SteinCover extends StatelessWidget {
  const SteinCover({
    super.key,
    required this.src,
    this.seed,
    this.index,
    this.width,
    this.height,
    this.borderRadius = BorderRadius.zero,
  });

  final String? src;
  final int? seed;
  final int? index;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;

  Widget _placeholder() => SteinGradientCover(
    seed: seed,
    index: index,
    width: width,
    height: height,
    borderRadius: borderRadius,
  );

  @override
  Widget build(BuildContext context) {
    final String? url = src?.trim();
    if (url == null || url.isEmpty) {
      return _placeholder();
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: BoxFit.cover,
        cacheWidth: 320,
        gaplessPlayback: true,
        loadingBuilder: (
          BuildContext context,
          Widget child,
          ImageChunkEvent? progress,
        ) => progress == null ? child : _placeholder(),
        errorBuilder: (
          BuildContext context,
          Object error,
          StackTrace? stackTrace,
        ) => _placeholder(),
      ),
    );
  }
}