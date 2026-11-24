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

import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/widgets.dart';

class VideoSheetLayout extends SingleChildRenderObjectWidget {
  const VideoSheetLayout({
    super.key,
    required this.maxWidth,
    required this.padding,
    required Widget super.child,
  });

  final double maxWidth;
  final double padding;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderVideoSheetLayout(
      maxWidth: maxWidth,
      padding: padding,
    );
  }
}

class _RenderVideoSheetLayout extends RenderProxyBox {
  _RenderVideoSheetLayout({
    required this._maxWidth,
    required this._padding,
  });

  Offset _offset = .zero;
  final double _maxWidth;
  final double _padding;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;
    final isPortrait = size.isPortrait;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    final childWidth = isPortrait
        ? maxWidth
        : math.min(_maxWidth, maxWidth * 0.5);
    final childHeight = (isPortrait ? maxHeight * 0.7 : maxHeight);
    child!.layout(
      BoxConstraints.tightFor(
        width: childWidth,
        height: childHeight - _padding,
      ),
    );
    _offset = Offset(maxWidth - childWidth, maxHeight - childHeight);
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
