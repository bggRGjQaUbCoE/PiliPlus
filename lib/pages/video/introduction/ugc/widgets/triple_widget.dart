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

import 'dart:math' show pi;

import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _kTwoPi = 2 * pi;
const _kStartAngle = -pi / 2;

class TripleWidget extends SingleChildRenderObjectWidget {
  const TripleWidget({
    super.key,
    required this.size,
    required this.color,
    this.strokeWidth = 2,
    required this.animation,
    required Widget super.child,
  });

  final double size;
  final Color color;
  final double strokeWidth;
  final Animation<double> animation;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderArc(
      preferredSize: size,
      color: color,
      animation: animation,
      strokeWidth: strokeWidth,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderArc renderObject,
  ) {
    renderObject
      ..preferredSize = size
      ..color = color
      ..strokeWidth = strokeWidth;
  }
}

class RenderArc extends RenderProxyBox {
  RenderArc({
    required this._preferredSize,
    required this._color,
    required this._strokeWidth,
    required this._animation,
  }) {
    _animation.addListener(_onProgressChanged);
    _paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = .stroke;
  }

  late Paint _paint;

  final Animation<double> _animation;

  void _onProgressChanged() {
    markNeedsPaint();
  }

  Color _color;
  Color get color => _color;
  set color(Color value) {
    if (_color == value) return;
    _color = value;
    _paint.color = color;
    markNeedsPaint();
  }

  double _strokeWidth;
  double get strokeWidth => _strokeWidth;
  set strokeWidth(double value) {
    if (_strokeWidth == value) return;
    _strokeWidth = value;
    _paint.strokeWidth = value;
    markNeedsPaint();
  }

  double _preferredSize;
  double get preferredSize => _preferredSize;
  set preferredSize(double value) {
    if (_preferredSize == value) return;
    _preferredSize = value;
    markNeedsLayout();
  }

  Offset _offset = .zero;

  @override
  void performLayout() {
    final preferredSize = Size.square(_preferredSize);
    child!.layout(BoxConstraints.tight(preferredSize));
    final actualSize = constraints.constrain(preferredSize);
    if (actualSize.width > _preferredSize ||
        actualSize.height > _preferredSize) {
      _offset = Offset(
        (actualSize.width - _preferredSize) / 2,
        (actualSize.height - _preferredSize) / 2,
      );
    } else {
      _offset = .zero;
    }
    size = actualSize;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_offset != .zero) offset += _offset;
    context.paintChild(child!, offset);

    final progress = _animation.value;
    if (progress == 0) return;

    final radius = _preferredSize / 2;
    final rect = Rect.fromCircle(
      center: offset + Offset(radius, radius),
      radius: radius,
    );

    context.canvas.drawArc(
      rect,
      _kStartAngle,
      -progress * _kTwoPi,
      false,
      _paint,
    );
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
  void dispose() {
    _animation.removeListener(_onProgressChanged);
    super.dispose();
  }
}
