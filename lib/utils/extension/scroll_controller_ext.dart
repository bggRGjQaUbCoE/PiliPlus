import 'package:flutter/widgets.dart'
    show ScrollController, Curves, ScrollPosition;

extension ScrollControllerExt on ScrollController {
  void animToTop() => animTo(0);

  void animTo(
    double offset, {
    Duration duration = const Duration(milliseconds: 500),
  }) {
    if (!hasClients) return;
    position.animTo(offset, duration: duration);
  }

  void jumpToTop() {
    if (!hasClients) return;
    position.jumpToTop();
  }
}

extension ScrollPositionExt on ScrollPosition {
  void animToTop() => animTo(0);

  void animTo(
    double offset, {
    Duration duration = const Duration(milliseconds: 500),
  }) {
    if ((offset - pixels).abs() >= viewportDimension * 7) {
      jumpTo(offset);
    } else {
      animateTo(
        offset,
        duration: duration,
        curve: Curves.easeInOut,
      );
    }
  }

  void jumpToTop() {
    jumpTo(0);
  }
}
