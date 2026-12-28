/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

// ignore_for_file: constant_identifier_names

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart'
    show kScreenRatio;
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter/rendering.dart' show BoxConstraints;

enum VideoLayoutType { V, HLV, HLH, SH, HS, SV }

VideoLayoutType defineVideoLayoutType(
  BoxConstraints constraints, {
  required bool horizontalScreen,
  required bool isVertical,
}) {
  if (!horizontalScreen) return .V;

  final maxWidth = constraints.maxWidth;
  final maxHeight = constraints.maxHeight;

  final ratio = maxWidth / maxHeight;
  if (ratio >= kScreenRatio) {
    return isVertical
        ? .HLV
        : ratio > 2.2
        ? .SH
        : .HLH;
  }
  if (maxWidth / Style.aspectRatio16x9 < 0.4 * maxHeight) {
    return .V;
  }
  return isVertical ? .SV : .HS;
}

class VideoLayoutConstraints extends BoxConstraints {
  const VideoLayoutConstraints({
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    required this.theme,
    required this.isVertical,
    required this.padding,
    required this.layoutType,
  });

  VideoLayoutConstraints.tight(
    super.size, {
    required this.theme,
    required this.isVertical,
    required this.padding,
    required this.layoutType,
  }) : super.tight();

  const VideoLayoutConstraints.tightFor({
    super.width,
    super.height,
    required this.theme,
    required this.isVertical,
    required this.padding,
    required this.layoutType,
  }) : super.tightFor();

  const VideoLayoutConstraints.tightForFinite({
    super.width,
    super.height,
    required this.theme,
    required this.isVertical,
    required this.padding,
    required this.layoutType,
  }) : super.tightForFinite();

  VideoLayoutConstraints.loose(
    super.size, {
    required this.theme,
    required this.isVertical,
    required this.padding,
    required this.layoutType,
  }) : super.loose();

  const VideoLayoutConstraints.expand({
    super.width,
    super.height,
    required this.theme,
    required this.isVertical,
    required this.padding,
    required this.layoutType,
  }) : super.expand();

  VideoLayoutConstraints.fromViewConstraints(
    super.constraints, {
    required this.theme,
    required this.isVertical,
    required this.padding,
    required this.layoutType,
  }) : super.fromViewConstraints();

  final int theme;
  final bool isVertical;
  final EdgeInsets padding;
  final VideoLayoutType layoutType;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other.runtimeType != runtimeType) {
      return false;
    }
    return other is VideoLayoutConstraints &&
        other.theme == theme &&
        other.layoutType == layoutType &&
        other.isVertical == isVertical &&
        other.padding == padding &&
        other.minWidth == minWidth &&
        other.maxWidth == maxWidth &&
        other.minHeight == minHeight &&
        other.maxHeight == maxHeight;
  }

  @override
  int get hashCode => Object.hash(
    theme,
    layoutType,
    isVertical,
    padding,
    minWidth,
    maxWidth,
    minHeight,
    maxHeight,
  );

  @override
  String toString() {
    return 'VideoLayoutConstraints(theme=$theme, layoutType=$layoutType, isVertical=$isVertical, padding=$padding), ${super.toString()}';
  }
}
