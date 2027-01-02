import 'dart:math' as math;

import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:material_ui/material_ui.dart';

class UpPanelLayout {
  const UpPanelLayout._({
    required this.position,
    required this.readable,
    this.width,
    this.stripCardWidth,
    this.clearance = EdgeInsets.zero,
  });

  factory UpPanelLayout.forViewport({
    required UpPanelPosition preference,
    required double width,
    required bool adaptForDuo,
    required EdgeInsets sideClearance,
  }) {
    if (!adaptForDuo) {
      return UpPanelLayout._(
        position: preference,
        readable: false,
        width: preference == .top ? null : 64,
      );
    }

    final clearance = switch (preference) {
      .leftFixed || .leftDrawer => EdgeInsets.only(left: sideClearance.left),
      .rightFixed ||
      .rightDrawer => EdgeInsets.only(right: sideClearance.right),
      .top => sideClearance,
    };
    if (preference == .top) {
      return UpPanelLayout._(
        position: .top,
        readable: true,
        stripCardWidth: math.min(
          264,
          math.max(96, width - sideClearance.horizontal - 20),
        ),
        clearance: sideClearance,
      );
    }

    final isFixed = preference == .leftFixed || preference == .rightFixed;
    final available = width - clearance.horizontal;
    final maxFixedWidth = available - 272;
    if (isFixed && maxFixedWidth >= 148) {
      return UpPanelLayout._(
        position: preference,
        readable: true,
        width: math.min(
          (available * 0.32).clamp(168.0, 248.0).toDouble(),
          maxFixedWidth,
        ),
        clearance: clearance,
      );
    }

    return UpPanelLayout._(
      position: switch (preference) {
        .leftFixed => .leftDrawer,
        .rightFixed => .rightDrawer,
        _ => preference,
      },
      readable: true,
      width: math.min(272, math.max(0, available)),
      clearance: clearance,
    );
  }

  final UpPanelPosition position;
  final bool readable;
  final double? width;
  final double? stripCardWidth;
  final EdgeInsets clearance;

  bool get isTop => position == .top;
  bool get isDrawer => position == .leftDrawer || position == .rightDrawer;
  bool get denseSidebar => readable && (width ?? double.infinity) < 196;

  static const nameSize = 14.0;
  static const nameLineHeight = 1.2;

  static int stripNameLines(TextScaler textScaler) =>
      textScaler.scale(nameSize) > 20 ? 3 : 2;

  double? height(TextScaler textScaler) => !isTop
      ? null
      : readable
      ? math.max(
          62,
          (textScaler.scale(nameSize) *
                      nameLineHeight *
                      stripNameLines(textScaler))
                  .ceilToDouble() +
              24,
        )
      : 76;
}
