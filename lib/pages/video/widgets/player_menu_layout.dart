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

import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _offsetDy = 75.0;

class PlayerMenuLayout extends SingleChildRenderObjectWidget {
  const PlayerMenuLayout({
    super.key,
    required this.isFullScreen,
    required Widget super.child,
  });

  final bool isFullScreen;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderPlayerMenuLayout(
      isFullScreen: isFullScreen,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPlayerMenuLayout renderObject,
  ) {
    renderObject.isFullScreen = isFullScreen;
  }
}

class _RenderPlayerMenuLayout extends RenderProxyBox {
  _RenderPlayerMenuLayout({
    required this._isFullScreen,
  });

  bool _isFullScreen;
  set isFullScreen(bool value) {
    if (_isFullScreen == value) return;
    _isFullScreen = value;
    markNeedsLayout();
  }

  Offset _offset = .zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxHeight = constraints.maxHeight;
    final childSize =
        (child!..layout(constraints.loosen(), parentUsesSize: true)).size;
    final dy = _isFullScreen
        ? (math.max(_offsetDy, maxHeight * 0.25))
        : _offsetDy;
    _offset = Offset(0.0, maxHeight - dy - childSize.height);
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
}
