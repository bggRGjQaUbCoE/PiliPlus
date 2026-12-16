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

import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

enum _FontLayoutType { left, right }

const _kDividerExtent = 1.0;

class FontLayout
    extends SlottedMultiChildRenderObjectWidget<_FontLayoutType, RenderBox> {
  const FontLayout({
    super.key,
    required this.left,
    required this.right,
    required this.dividerColor,
  });

  final Widget left;
  final Widget right;
  final Color dividerColor;

  @override
  Iterable<_FontLayoutType> get slots => _FontLayoutType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .left => left,
    .right => right,
  };

  @override
  _RenderFontLayout createRenderObject(BuildContext context) {
    return _RenderFontLayout(dividerColor: dividerColor);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderFontLayout renderObject,
  ) {
    renderObject.dividerColor = dividerColor;
  }
}

class _RenderFontLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_FontLayoutType, RenderBox> {
  RenderBox get left => childForSlot(.left)!;
  RenderBox get right => childForSlot(.right)!;

  _RenderFontLayout({
    required this._dividerColor,
  });

  Color _dividerColor;
  late final _paint = Paint()
    ..color = _dividerColor
    ..strokeWidth = 1;
  set dividerColor(Color value) {
    if (_dividerColor == value) return;
    _dividerColor = value;
    _paint.color = value;
    markNeedsPaint();
  }

  late bool _isPortrait;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;
    _isPortrait = size.isPortrait;

    final left = this.left;
    final right = this.right;

    if (_isPortrait) {
      final childHeight = maxHeight / 2;
      left.layout(
        BoxConstraints.tightFor(width: maxWidth, height: childHeight),
      );
      setOffset(left, .zero);

      right.layout(
        BoxConstraints.tightFor(
          width: maxWidth,
          height: childHeight - _kDividerExtent,
        ),
      );
      setOffset(right, Offset(0.0, childHeight + _kDividerExtent));
    } else {
      var leftWidth = maxWidth * 0.65;

      left.layout(
        BoxConstraints.tightFor(width: leftWidth, height: maxHeight),
      );
      setOffset(left, .zero);

      leftWidth += _kDividerExtent;
      right.layout(
        BoxConstraints.tightFor(width: maxWidth - leftWidth, height: maxHeight),
      );
      setOffset(right, Offset(leftWidth, 0.0));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final left = this.left;
    final leftOffset = getOffset(left) + offset;
    context.paintChild(left, leftOffset);

    final right = this.right;
    final leftSize = left.size;

    if (_isPortrait) {
      final dy = leftOffset.dy + leftSize.height + 0.5;
      context.canvas.drawLine(
        Offset(leftOffset.dx, dy),
        Offset(leftOffset.dx + leftSize.width, dy),
        _paint,
      );
    } else {
      final dx = leftOffset.dx + leftSize.width + 0.5;
      context.canvas.drawLine(
        Offset(dx, leftOffset.dy),
        Offset(dx, leftOffset.dy + leftSize.height),
        _paint,
      );
    }

    context.paintChild(right, getOffset(right) + offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children) {
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    return false;
  }
}
