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

// ignore_for_file: library_private_types_in_public_api

import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/slotted_layout_helper.dart';
import 'package:PiliPlus/plugin/pl_player/models/bottom_control_type.dart';
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        TransformLayer,
        BoxParentData,
        ContainerRenderObjectMixin,
        RenderBoxContainerDefaultsMixin,
        MultiChildLayoutParentData;
import 'package:flutter/widgets.dart';

enum _PlayerBarType { left, right }

class PlayerBar
    extends SlottedMultiChildRenderObjectWidget<_PlayerBarType, RenderBox> {
  const PlayerBar({
    super.key,
    required this.left,
    required this.right,
  });

  final Widget left;
  final Widget right;

  @override
  _RenderPlayerBar createRenderObject(BuildContext context) {
    return _RenderPlayerBar();
  }

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .left => left,
    .right => right,
  };

  @override
  Iterable<_PlayerBarType> get slots => _PlayerBarType.values;
}

class _RenderPlayerBar extends RenderBox
    with
        SlottedContainerRenderObjectMixin<_PlayerBarType, RenderBox>,
        SlottedLayoutMixin<_PlayerBarType> {
  RenderBox get left => childForSlot(.left)!;
  RenderBox get right => childForSlot(.right)!;

  @override
  Iterable<_PlayerBarType> get slots => _PlayerBarType.values;

  Matrix4? _transform;

  @override
  void performLayout() {
    _transform = null;
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;

    final c = PlayerBarConstraints(
      maxWidth: .infinity,
      width: maxWidth,
      height: constraints.maxHeight,
    );
    final left = this.left..layout(c, parentUsesSize: true);
    final right = this.right..layout(c, parentUsesSize: true);

    final leftSize = left.size;
    final rightSize = right.size;

    final leftParentData = left.parentData as BoxParentData;
    final rightParentData = right.parentData as BoxParentData;

    final leftWidth = leftSize.width;
    final rightWidth = rightSize.width;
    final totalWidth = leftWidth + rightWidth;
    final height = math.max(leftSize.height, rightSize.height);
    size = constraints.constrainDimensions(maxWidth, height);

    leftParentData.offset = Offset(0.0, (height - leftSize.height) / 2);
    if (totalWidth <= maxWidth) {
      rightParentData.offset = Offset(
        maxWidth - rightWidth,
        (height - rightSize.height) / 2,
      );
    } else {
      final scale = maxWidth / totalWidth;
      _transform = Matrix4.identity()
        ..translateByDouble(0.0, height * (1 - scale) / 2, 0.0, 1.0)
        ..scaleByDouble(scale, scale, scale, 1.0);
      rightParentData.offset = Offset(
        leftWidth,
        (height - rightSize.height) / 2,
      );
    }
  }

  void defaultPaint(PaintingContext context, Offset offset) {
    for (final child in children) {
      context.paintChild(child, getOffset(child) + offset);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_transform != null) {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform!,
        defaultPaint,
        oldLayer: layer as TransformLayer?,
      );
    } else {
      defaultPaint(context, offset);
      layer = null;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) {
        return super.hitTestChildren(result, position: position);
      },
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final Offset offset = getOffset(child);
    if (_transform != null) {
      transform
        ..translateByDouble(offset.dx * _transform!.storage[0], offset.dy, 0, 1)
        ..multiply(_transform!);
    } else {
      transform.translateByDouble(offset.dx, offset.dy, 0, 1);
    }
  }
}

class PlayerBarConstraints extends BoxConstraints {
  const PlayerBarConstraints({
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    required this.width,
    required this.height,
  });

  final double width;
  final double height;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other.runtimeType != runtimeType) {
      return false;
    }
    return other is PlayerBarConstraints &&
        other.width == width &&
        other.height == height &&
        other.minWidth == minWidth &&
        other.maxWidth == maxWidth &&
        other.minHeight == minHeight &&
        other.maxHeight == maxHeight;
  }

  @override
  int get hashCode =>
      Object.hash(width, height, minWidth, maxWidth, minHeight, maxHeight);

  @override
  String toString() {
    return 'PlayerBarConstraints(width=$width, height=$height), ${super.toString()}';
  }
}

class PlayerBarRow extends MultiChildRenderObjectWidget {
  const PlayerBarRow({
    super.key,
    super.children,
    required this.isFullScreen,
  });

  final bool isFullScreen;

  @override
  _RenderPlayerBarRow createRenderObject(BuildContext context) {
    return _RenderPlayerBarRow(isFullScreen: isFullScreen);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPlayerBarRow renderObject,
  ) {
    renderObject.isFullScreen = isFullScreen;
  }
}

const kPlayerItemMediumSize = 35.0;
const kPlayerItemSize = 42.0;

class _RenderPlayerBarRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MultiChildLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MultiChildLayoutParentData> {
  _RenderPlayerBarRow({
    required this._isFullScreen,
  });

  bool _isFullScreen;
  set isFullScreen(bool value) {
    if (_isFullScreen == value) return;
    _isFullScreen = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MultiChildLayoutParentData) {
      child.parentData = MultiChildLayoutParentData();
    }
  }

  @override
  void performLayout() {
    final constraints = this.constraints as PlayerBarConstraints;

    double height = 0.0;
    var child = firstChild;
    final double itemWidth = constraints.width > 400
        ? kPlayerItemSize
        : kPlayerItemMediumSize;
    while (child != null) {
      final parentData = child.parentData as MultiChildLayoutParentData;
      var id = parentData.id as BottomControlType?;
      bool hide = false;
      if (id == .fit || id == .qa) {
        id = null;
        hide = !_isFullScreen && constraints.width < 500;
      }
      final childSize =
          (child..layout(
                hide
                    ? const BoxConstraints.tightFor(width: 0, height: 0)
                    : id != null
                    ? BoxConstraints(maxWidth: itemWidth)
                    : const BoxConstraints(),
                parentUsesSize: true,
              ))
              .size;
      if (childSize.height > height) height = childSize.height;
      child = parentData.nextSibling;
    }

    child = firstChild;
    var dx = 0.0;
    while (child != null) {
      final childSize = child.size;
      final parentData = (child.parentData as MultiChildLayoutParentData)
        ..offset = Offset(dx, (height - childSize.height) / 2);
      dx += childSize.width;
      child = parentData.nextSibling;
    }
    size = constraints.constrainDimensions(dx, height);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
