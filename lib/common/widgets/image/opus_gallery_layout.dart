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

import 'package:PiliPlus/common/style.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';

class OpusGalleryLayout extends SingleChildRenderObjectWidget {
  const OpusGalleryLayout({
    super.key,
    required this.width,
    required this.height,
    required Widget super.child,
  });

  final double width;
  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderOpusGalleryLayout(
      width: width,
      height: height,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderOpusGalleryLayout renderObject,
  ) {
    renderObject
      ..width = width
      ..height = height;
  }
}

class _RenderOpusGalleryLayout extends RenderProxyBox {
  _RenderOpusGalleryLayout({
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

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final childWidth = math.min(_width, maxWidth);
    final aspectRatio = math.max(_width / _height, Style.aspectRatio16x9);
    final childSize = Size(maxWidth, childWidth / aspectRatio);
    child!.layout(BoxConstraints.tight(childSize));
    size = constraints.constrain(childSize);
  }
}
