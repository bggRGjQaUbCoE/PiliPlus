import 'package:PiliPlus/common/style.dart';

typedef VideoLayoutInfo = ({bool isVertical, double ratio});

class Dimension {
  final int width;
  final int height;

  bool? get isCacheWidth => width <= height;

  VideoLayoutInfo get layoutInfo => calcLayoutInfo(width, height);

  static const VideoLayoutInfo kVideoLayoutInfo = (
    isVertical: false,
    ratio: Style.aspectRatio16x9,
  );

  static VideoLayoutInfo calcLayoutInfo(int width, int height) {
    final ratio = width / height;
    final isVertical = ratio < Style.aspectRatio16x9;
    return (isVertical: isVertical, ratio: ratio);
  }

  Dimension({
    bool rotate = false,
    required int width,
    required int height,
  }) : width = rotate ? height : width,
       height = rotate ? width : height;

  static Dimension? fromJson(Map<String, dynamic> json) {
    try {
      return Dimension(
        rotate: json['rotate'] == 1,
        width: json['width'],
        height: json['height'],
      );
    } catch (_) {}
    return null;
  }

  @override
  String toString() => 'width: $width, height: $height';
}
