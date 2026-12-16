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

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _kPadding = 5.0;
const _kPaddingS = 2 * _kPadding;
const _kMargin = 12.0;

class ScreenshotLayout extends SingleChildRenderObjectWidget {
  const ScreenshotLayout({
    super.key,
    required Widget super.child,
    required this.color,
  });

  final Color color;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderPayCoinsLayout(color: color);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    // ignore: library_private_types_in_public_api
    _RenderPayCoinsLayout renderObject,
  ) {
    renderObject.color = color;
  }
}

class _RenderPayCoinsLayout extends RenderProxyBox {
  _RenderPayCoinsLayout({
    required this._color,
  }) {
    _paint = Paint()..color = _color;
  }

  late Paint _paint;
  Color _color;
  set color(Color value) {
    if (_color == value) return;
    _color = value;
    _paint.color = value;
    markNeedsPaint();
  }

  Offset _offset = .zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;
    final childWidth = math.min(size.width / 3, 350.0);
    final childSize =
        (child!..layout(
              BoxConstraints.tightFor(width: childWidth),
              parentUsesSize: true,
            ))
            .size;

    _offset = Offset(
      (size.width - childSize.width) - _kMargin,
      (size.height - childSize.height) / 2,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    offset += _offset;
    final childSize = child!.size;
    context.canvas.drawRect(
      .fromLTWH(
        offset.dx - _kPadding,
        offset.dy - _kPadding,
        childSize.width + _kPaddingS,
        childSize.height + _kPaddingS,
      ),
      _paint,
    );
    super.paint(context, offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: _offset,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) {
        assert(transformed == position - _offset);
        child!.hitTest(result, position: transformed);
        return transformed.dx >= 0.0 &&
            transformed.dx < child!.size.width &&
            transformed.dy >= 0.0;
      },
    );
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    transform.translateByDouble(_offset.dx, _offset.dy, 0.0, 1.0);
  }
}
