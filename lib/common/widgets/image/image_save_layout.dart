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

part of 'image_save.dart';

class _ImageCover extends SingleChildRenderObjectWidget {
  const _ImageCover({
    required this.type,
    required this.radius,
    required this.color,
    required Widget super.child,
  });

  final Color color;
  final Radius radius;
  final _ImageCoverType type;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderImageCover(
      color: color,
      type: type,
      radius: radius,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderImageCover renderObject,
  ) {
    renderObject.color = color;
  }
}

class _RenderImageCover extends RenderProxyBox {
  _RenderImageCover({
    required this._type,
    required this._radius,
    required this._color,
  }) {
    _paint = Paint()..color = _color;
  }

  final Radius _radius;
  final _ImageCoverType _type;

  late Paint _paint;
  Color _color;
  set color(Color value) {
    if (_color == value) return;
    _color = value;
    _paint.color = _color;
    markNeedsPaint();
  }

  Offset _offset = .zero;
  double _imageHeight = 0.0;

  @override
  void performLayout() {
    final constraints = this.constraints;
    const padding = 2 * Style.safeSpace;
    final shortestSide = math.min(constraints.maxWidth, constraints.maxHeight);
    final double width;
    switch (_type) {
      case .portrait:
        width = (shortestSide * 0.8) * _type.aspectRatio - padding;
      case .landscape:
        width = shortestSide - 16 - padding;
    }
    _imageHeight = width / _type.aspectRatio;
    final childSize =
        (child!..layout(
              BoxConstraints.tightFor(width: width),
              parentUsesSize: true,
            ))
            .size;
    _offset = Offset(
      (constraints.maxWidth - childSize.width) / 2,
      (constraints.maxHeight - childSize.height) / 2,
    );
    size = constraints.biggest;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    offset += _offset;
    context.canvas.drawRRect(
      .fromRectAndRadius(offset & child!.size, _radius),
      _paint,
    );
    context.paintChild(child!, offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: _offset,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) {
        assert(transformed == position - _offset);
        if (transformed.dy > _imageHeight) {
          return child!.hitTest(result, position: transformed);
        }
        return false;
      },
    );
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    transform.translateByDouble(_offset.dx, _offset.dy, 0.0, 1.0);
  }
}
