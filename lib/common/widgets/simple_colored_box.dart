import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';

class SimpleColoredBox extends ColoredBox {
  const SimpleColoredBox({
    super.key,
    required super.color,
    super.isAntiAlias,
    super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderSimpleColoredBox(color: color, isAntiAlias: isAntiAlias);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSimpleColoredBox renderObject,
  ) {
    renderObject
      ..color = color
      ..isAntiAlias = isAntiAlias;
  }
}

class RenderSimpleColoredBox extends RenderProxyBox {
  RenderSimpleColoredBox({
    required this._color,
    required this._isAntiAlias,
  }) : _paint = Paint()
         ..color = _color
         ..isAntiAlias = _isAntiAlias;

  late final Paint _paint;

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    _paint.color = value;
    markNeedsPaint();
  }

  bool _isAntiAlias;
  set isAntiAlias(bool value) {
    if (value == _isAntiAlias) return;
    _isAntiAlias = value;
    _paint.isAntiAlias = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size > Size.zero) {
      context.canvas.drawRect(offset & size, _paint);
    }
    if (child != null) {
      context.paintChild(child!, offset);
    }
  }
}
