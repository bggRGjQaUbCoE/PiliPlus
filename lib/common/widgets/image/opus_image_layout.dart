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

import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/widgets.dart';

class OpusImageLayout extends SingleChildRenderObjectWidget {
  const OpusImageLayout({
    super.key,
    required this.width,
    required this.height,
    required Widget super.child,
  });

  final double width;
  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderOpusImageLayout(
      width: width,
      height: height,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderOpusImageLayout renderObject,
  ) {
    renderObject
      ..width = width
      ..height = height;
  }
}

class _RenderOpusImageLayout extends RenderProxyBox {
  _RenderOpusImageLayout({
    required this._width,
    required this._height,
  });

  double _width;
  set width(double value) {
    if (_width == value) return;
    _width = value;
    markNeedsLayout();
  }

  double _height;
  set height(double value) {
    if (_height == value) return;
    _height = value;
    markNeedsLayout();
  }

  Offset _offset = .zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final double childWidth;
    if (maxWidth > _width) {
      _offset = Offset((maxWidth - _width) / 2, 0.0);
      childWidth = _width;
    } else {
      _offset = .zero;
      childWidth = maxWidth;
    }
    final childSize = Size(childWidth, childWidth * (_height / _width));
    child!.layout(BoxConstraints.tight(childSize));
    size = constraints.constrain(childSize);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.paintChild(child!, offset + _offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: _offset,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) {
        assert(transformed == position - _offset);
        return child!.hitTest(result, position: transformed);
      },
    );
  }

  @override
  void applyPaintTransform(covariant RenderObject child, Matrix4 transform) {
    transform.translateByDouble(_offset.dx, _offset.dy, 0.0, 1.0);
  }
}
