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

import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart'
    show kIndicatorSize, displacement;
import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        RenderProxyBox,
        LayerHandle,
        ClipRectLayer,
        TransformLayer;
import 'package:flutter/widgets.dart';

enum _RefreshType { indicator, body }

class RefreshLayout
    extends SlottedMultiChildRenderObjectWidget<_RefreshType, RenderBox> {
  const RefreshLayout({
    super.key,
    required this.indicator,
    required this.body,
  });

  final Widget? indicator;
  final Widget body;

  @override
  Iterable<_RefreshType> get slots => _RefreshType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .indicator => indicator,
    .body => body,
  };

  @override
  _RenderRefreshLayout createRenderObject(BuildContext context) {
    return _RenderRefreshLayout();
  }
}

class _RenderRefreshLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_RefreshType, RenderBox> {
  RenderBox? get indicator => childForSlot(.indicator);
  RenderBox get body => childForSlot(.body)!;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;

    final body = this.body..layout(constraints);
    setOffset(body, .zero);

    final indicator = this.indicator;
    if (indicator != null) {
      indicator.layout(_kIndicatorC);
      setOffset(
        indicator,
        Offset((constraints.maxWidth - kIndicatorSize) / 2, 0.0),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(body);
    doPaint(indicator);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return onHitTest(body, result, position: position);
  }
}

class RefreshInficatorLayout extends SingleChildRenderObjectWidget {
  const RefreshInficatorLayout({
    super.key,
    required this.scale,
    required this.position,
    required Widget super.child,
  });

  final Animation<double> scale;
  final Animation<double> position;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderRefreshInficatorLayout(
      scale: scale,
      position: position,
    );
  }
}

const _kHalfIndicatorSize = kIndicatorSize / 2;
const _kIndicatorSize = Size(kIndicatorSize, kIndicatorSize);
const _kIndicatorC = BoxConstraints.tightFor(
  width: kIndicatorSize,
  height: kIndicatorSize,
);

class _RenderRefreshInficatorLayout extends RenderProxyBox {
  _RenderRefreshInficatorLayout({
    required this._scale,
    required this._position,
  }) : _scaleFactor = _scale.value,
       _heightFactor = _position.value {
    _updateDy();
    _updateTransform();
    _scale.addListener(_scaleListener);
    _position.addListener(_positionListener);
  }

  final Animation<double> _scale;

  final Animation<double> _position;

  double _dy = -kIndicatorSize;
  void _updateDy() {
    _dy = (kIndicatorSize + displacement) * _heightFactor - kIndicatorSize;
  }

  double _heightFactor;
  double get heightFactor => _heightFactor;
  set heightFactor(double value) {
    if (_heightFactor == value) return;
    _heightFactor = value;
    _updateDy();
    if (value > 0.0) {
      markNeedsPaint();
    }
  }

  final Matrix4 _transform = Matrix4.diagonal3Values(1.0, 1.0, 1.0);
  void _updateTransform() {
    final scale = 1 - _scaleFactor;
    _transform
      ..[0] = _scaleFactor
      ..[5] = _scaleFactor
      ..[12] = scale * _kHalfIndicatorSize
      ..[13] = scale * (_kHalfIndicatorSize + _dy);
  }

  double _scaleFactor;
  double get scaleFactor => _scaleFactor;
  set scaleFactor(double value) {
    if (_scaleFactor == value) return;
    _scaleFactor = value;
    if (value > 0.0) {
      _updateTransform();
      markNeedsPaint();
    }
  }

  void _scaleListener() {
    scaleFactor = _scale.value;
  }

  void _positionListener() {
    heightFactor = _position.value;
  }

  @override
  void performLayout() {
    child!.layout(_kIndicatorC);
    size = _kIndicatorSize;
  }

  void _onPaint(PaintingContext context, Offset offset) {
    context.paintChild(
      child!,
      Offset(0.0, _dy), // Offset(0.0, offset.dy + _dy)
    );
  }

  void _onScale(PaintingContext context, Offset offset) {
    if (_scaleFactor == 1.0) {
      _transformLayer.layer = null;
      _onPaint(context, offset);
      return;
    }
    _transformLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      _onPaint,
      oldLayer: _transformLayer.layer,
    );
  }

  void _onClip(PaintingContext context, Offset offset) {
    _clipRectLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      offset & Size(kIndicatorSize, kIndicatorSize + _dy),
      _onScale,
      oldLayer: _clipRectLayer.layer,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_dy > 0) {
      _clipRectLayer.layer = null;
      _onScale(context, offset);
    } else {
      _onClip(context, offset);
    }
  }

  final LayerHandle<ClipRectLayer> _clipRectLayer = .new();
  final LayerHandle<TransformLayer> _transformLayer = .new();

  @override
  void dispose() {
    _scale.removeListener(_scaleListener);
    _position.removeListener(_positionListener);
    _clipRectLayer.layer = null;
    _transformLayer.layer = null;
    super.dispose();
  }

  @override
  bool get isRepaintBoundary => true;
}
