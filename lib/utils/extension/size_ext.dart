import 'dart:ui' show Size;

import 'package:flutter/rendering.dart' show BoxConstraints, SliverConstraints;
import 'package:flutter/widgets.dart' show Orientation;

const _kWidth = 600.0;

extension SizeExt on Size {
  bool get isPortrait => width < _kWidth || height >= width;

  Orientation get orientation => width > height ? .landscape : .portrait;
}

extension BoxConstraintsExt on BoxConstraints {
  bool get isPortrait => maxWidth < _kWidth || maxHeight >= maxWidth;
}

extension SliverConstraintsExt on SliverConstraints {
  bool get isPortrait =>
      crossAxisExtent < _kWidth || viewportMainAxisExtent >= crossAxisExtent;
}
