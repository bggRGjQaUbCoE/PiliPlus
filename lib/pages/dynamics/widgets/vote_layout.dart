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

import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

enum _VoteType { left, right }

class VoteLayout
    extends SlottedMultiChildRenderObjectWidget<_VoteType, RenderBox> {
  const VoteLayout({
    super.key,
    required this.left,
    required this.right,
  });

  final Widget left;
  final Widget right;

  @override
  Iterable<_VoteType> get slots => _VoteType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .left => left,
    .right => right,
  };

  @override
  _RenderVoteLayout createRenderObject(BuildContext context) {
    return _RenderVoteLayout();
  }
}

class _RenderVoteLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_VoteType, RenderBox> {
  RenderBox get left => childForSlot(.left)!;
  RenderBox get right => childForSlot(.right)!;

  @override
  void performLayout() {
    const kMaxWidth = 600.0;

    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final shortestSide = math.min(maxWidth, constraints.maxHeight);
    final isPortrait = maxWidth < kMaxWidth || shortestSide >= kMaxWidth;

    final width = math.min(maxWidth, kMaxWidth);
    if (isPortrait) {
      final childC = constraints.copyWith(maxWidth: width);

      final left = this.left..layout(childC, parentUsesSize: true);
      final leftHeight = left.size.height;
      setOffset(left, .zero);

      final right = this.right
        ..layout(
          childC.copyWith(maxHeight: childC.maxHeight - leftHeight),
          parentUsesSize: true,
        );
      setOffset(right, Offset(0.0, leftHeight));

      size = constraints.constrainDimensions(
        width,
        leftHeight + right.size.height,
      );
    } else {
      const spacing = 12.0;
      final childWidth = (width - spacing) / 2;
      final childC = constraints.copyWith(maxWidth: childWidth);

      final left = this.left..layout(childC, parentUsesSize: true);
      setOffset(left, .zero);

      final right = this.right..layout(childC, parentUsesSize: true);
      setOffset(right, Offset(childWidth + spacing, 0));

      size = constraints.constrainDimensions(
        width,
        math.max(left.size.height, right.size.height),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox child) {
      context.paintChild(child, getOffset(child) + offset);
    }

    doPaint(left);
    doPaint(right);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final type in _VoteType.values) {
      final child = childForSlot(type);
      if (child == null) continue;
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    return false;
  }
}
