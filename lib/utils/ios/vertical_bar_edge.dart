import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum IOSVerticalBarEdge { left, right }

enum MainNavigationPlacement { verticalGlass, bottomGlass, bottom, sidebar }

class IOSNavigationLayout {
  const IOSNavigationLayout({
    this.supportsGlassTabs = false,
    this.regularWidth = false,
    this.verticalBar,
    this.topObstruction,
    this.inlineHeader,
  });

  final bool supportsGlassTabs;
  final bool regularWidth;
  final IOSVerticalBarLayout? verticalBar;
  final double? topObstruction;
  final IOSInlineHeaderLayout? inlineHeader;

  EdgeInsets contentPadding(EdgeInsets safeArea, Size size) {
    if (verticalBar case final bar?) return bar.contentPadding(safeArea);
    final actualTop = topObstruction;
    return safeArea.copyWith(
      bottom: 0,
      top: actualTop == null
          ? safeArea.top
          : (actualTop * size.height).clamp(0, safeArea.top).toDouble(),
    );
  }

  Rect? inlineHeaderIn(
    Size size,
    EdgeInsets safeArea, {
    required double height,
    required double minWidth,
  }) {
    final header = inlineHeader;
    if (!supportsGlassTabs ||
        !regularWidth ||
        verticalBar != null ||
        size.width >= size.height ||
        header == null) {
      return null;
    }
    return header.fit(
      size,
      safeArea,
      topLimit: contentPadding(safeArea, size).top,
      height: height,
      minWidth: minWidth,
    );
  }

  MainNavigationPlacement placement({
    required bool isPortrait,
    required bool prefersSidebar,
  }) {
    if (verticalBar != null) return .verticalGlass;
    if (isPortrait &&
        (!prefersSidebar || (supportsGlassTabs && regularWidth))) {
      return supportsGlassTabs ? .bottomGlass : .bottom;
    }
    return .sidebar;
  }

  static const _channel = EventChannel(
    'com.example.piliplus/vertical_bar_edge',
  );

  static Stream<IOSNavigationLayout> get changes =>
      _channel.receiveBroadcastStream().map((value) {
        if (value case {
          'supportsGlassTabs': final bool supportsGlassTabs,
          'regularWidth': final bool regularWidth,
        }) {
          return IOSNavigationLayout(
            supportsGlassTabs: supportsGlassTabs,
            regularWidth: regularWidth,
            verticalBar: IOSVerticalBarLayout._fromMessage(
              value['verticalBar'],
            ),
            topObstruction: switch (value['topObstruction']) {
              null => null,
              final num amount when amount >= 0 && amount <= 1 =>
                amount.toDouble(),
              _ => throw FormatException('Invalid top obstruction: $value'),
            },
            inlineHeader: IOSInlineHeaderLayout._fromMessage(
              value['inlineHeader'],
            ),
          );
        }
        throw FormatException('Invalid iOS navigation layout: $value');
      });
}

class IOSInlineHeaderLayout {
  const IOSInlineHeaderLayout(this.status, this.obstructions);

  final Rect status;
  final List<Rect> obstructions;

  Rect? fit(
    Size size,
    EdgeInsets safeArea, {
    required double topLimit,
    required double height,
    required double minWidth,
  }) {
    if (topLimit < height) return null;
    final y = (status.center.dy * size.height - height / 2)
        .clamp(0, topLimit - height)
        .toDouble();
    final area = Rect.fromLTRB(
      safeArea.left + 14,
      y,
      size.width - safeArea.right - 14,
      y + height,
    );
    if (area.width < minWidth) return null;

    final blocked = [
      _scaleRect(status, size).inflate(8),
      for (final region in obstructions) _scaleRect(region, size).inflate(8),
    ]..sort((a, b) => a.left.compareTo(b.left));
    var start = area.left;
    Rect? best;
    void considerGap(double end) {
      if (end - start >= minWidth &&
          (best == null || end - start > best!.width)) {
        best = Rect.fromLTRB(start, area.top, end, area.bottom);
      }
    }

    for (final region in blocked) {
      if (!area.overlaps(region)) continue;
      considerGap(region.left);
      start = math.max(start, region.right);
    }
    considerGap(area.right);
    return best;
  }

  static IOSInlineHeaderLayout? _fromMessage(Object? value) => switch (value) {
    null => null,
    {
      'status': final Object status,
      'obstructions': final List<Object?> regions,
    } =>
      IOSInlineHeaderLayout(_readRect(status), regions.map(_readRect).toList()),
    _ => throw FormatException('Invalid iOS inline header layout: $value'),
  };
}

Rect _readRect(Object? value) => switch (value) {
  [final num left, final num top, final num right, final num bottom] =>
    Rect.fromLTRB(
      left.toDouble(),
      top.toDouble(),
      right.toDouble(),
      bottom.toDouble(),
    ),
  _ => throw FormatException('Invalid iOS reserved region: $value'),
};

Rect _scaleRect(Rect fraction, Size size) => Rect.fromLTRB(
  fraction.left * size.width,
  fraction.top * size.height,
  fraction.right * size.width,
  fraction.bottom * size.height,
);

class IOSVerticalBarLayout {
  const IOSVerticalBarLayout(this.edge, this.occlusion);

  final IOSVerticalBarEdge edge;
  final Rect occlusion;

  EdgeInsets contentPadding(EdgeInsets padding) => EdgeInsets.only(
    top: padding.top,
    left: edge == .right ? padding.left : 0,
    right: edge == .left ? padding.right : 0,
  );

  EdgeInsets headerPadding(EdgeInsets padding) => EdgeInsets.only(
    left: edge == .left ? padding.left : 0,
    right: edge == .right ? padding.right : 0,
  );

  Rect occlusionIn(Size size) => _scaleRect(occlusion, size);

  static IOSVerticalBarLayout? _fromMessage(Object? value) => switch (value) {
    {'edge': final String edge, 'occlusion': final Object region} =>
      IOSVerticalBarLayout(
        IOSVerticalBarEdge.values.byName(edge),
        _readRect(region),
      ),
    null => null,
    _ => throw FormatException('Invalid iOS vertical bar layout: $value'),
  };
}

class DuoHeaderInsets extends InheritedWidget {
  const DuoHeaderInsets({
    super.key,
    required this.padding,
    this.inlineSearch = false,
    required super.child,
  });

  final EdgeInsets padding;
  final bool inlineSearch;

  static EdgeInsets of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DuoHeaderInsets>()?.padding ??
      EdgeInsets.zero;

  static bool hasInlineSearch(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DuoHeaderInsets>()
          ?.inlineSearch ??
      false;

  @override
  bool updateShouldNotify(DuoHeaderInsets oldWidget) =>
      oldWidget.padding != padding || oldWidget.inlineSearch != inlineSearch;
}
