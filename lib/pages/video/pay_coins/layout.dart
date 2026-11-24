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

part of 'view.dart';

class _PayCoinsLayout extends SingleChildRenderObjectWidget {
  const _PayCoinsLayout({
    required Widget super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderPayCoinsLayout();
  }
}

class _RenderPayCoinsLayout extends RenderProxyBox {
  Offset _offset = .zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;
    final isPortrait = size.isPortrait;
    final childWidth = math.min(525.0, size.width);
    final childSize =
        (child!..layout(
              BoxConstraints.tightFor(width: childWidth),
              parentUsesSize: true,
            ))
            .size;
    _offset = Offset(
      (size.width - childSize.width) / 2,
      (size.height - childSize.height) - (isPortrait ? 50 : 10),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset + _offset);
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
