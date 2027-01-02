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

import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart'
    show
        HitTestEntry,
        HitTestTarget,
        DoubleTapGestureRecognizer,
        HorizontalDragGestureRecognizer,
        kPrecisePointerHitSlop;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderProxyBox, BoxHitTestEntry, PipelineOwner;
import 'package:flutter/services.dart'
    show
        PointerEnterEventListener,
        PointerExitEventListener,
        MouseTrackerAnnotation;
import 'package:flutter/widgets.dart';

enum _DynLayoutType { left, right }

const _kSpacing = 12.0;

const _kDividerWidth = 4.0;
const _kDividerRadius = _kDividerWidth / 2;
const _kDividerDx = (_kSpacing - _kDividerWidth) / 2;

const _kIndicatorRadius = 1.5;
const _kIndicatorSpacing = 4.0 + _kDividerRadius;

class DynLayout
    extends SlottedMultiChildRenderObjectWidget<_DynLayoutType, RenderBox> {
  const DynLayout({
    super.key,
    required this.indicatorColor,
    required this.left,
    this.right,
  });

  final Color indicatorColor;
  final Widget left;
  final Widget? right;

  @override
  Iterable<_DynLayoutType> get slots => _DynLayoutType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .left => left,
    .right => right,
  };

  @override
  _RenderDynLayout createRenderObject(BuildContext context) {
    return _RenderDynLayout(indicatorColor: indicatorColor);
  }

  @override
  void updateRenderObject(BuildContext context, _RenderDynLayout renderObject) {
    renderObject.indicatorColor = indicatorColor;
  }
}

class _RenderDynLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_DynLayoutType, RenderBox>
    implements MouseTrackerAnnotation {
  RenderBox get left => childForSlot(.left)!;
  RenderBox? get right => childForSlot(.right);

  _RenderDynLayout({
    required this._indicatorColor,
  });

  Paint? _indicatorPaint;
  Paint get indicatorPaint =>
      _indicatorPaint ??= Paint()..color = _indicatorColor;
  Color _indicatorColor;
  set indicatorColor(Color value) {
    if (_indicatorColor == value) return;
    _indicatorColor = value;
    _indicatorPaint?.color = value;
    if (right != null) markNeedsPaint();
  }

  late final _dividerPaint = Paint()..color = const Color(0xFF287FD2);

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;

    final maxWidth = constraints.maxWidth;
    double padding = math.max(maxWidth / 2 - Grid.smallCardWidth, 0);

    final right = this.right;
    if (right == null) {
      _leftWidth = .infinity;
      _disposeGestureRecognizer();
      final left = this.left
        ..layout(
          BoxConstraints(
            maxWidth: maxWidth - 2 * padding,
            maxHeight: constraints.maxHeight,
          ),
        );
      setOffset(left, Offset(padding, 0.0));
    } else {
      _initGestureRecognizer();
      _padding = padding /= 4;
      _contentWidth = maxWidth - 2 * padding;
      final leftWidth = _contentWidth * _ratio;
      _leftWidth = leftWidth + padding;

      final left = this.left
        ..layout(
          BoxConstraints(
            maxWidth: leftWidth,
            maxHeight: constraints.maxHeight,
          ),
        );
      setOffset(left, Offset(padding, 0.0));

      right.layout(
        BoxConstraints(
          maxWidth: _contentWidth - leftWidth - _kSpacing,
          maxHeight: constraints.maxHeight,
        ),
      );
      setOffset(right, Offset(padding + leftWidth + _kSpacing, 0.0));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    final right = this.right;
    doPaint(left);
    doPaint(right);

    if (_isHovering || _isDragging) {
      context.canvas.drawRRect(
        .fromRectAndRadius(
          .fromLTWH(
            offset.dx + _leftWidth + _kDividerDx,
            offset.dy,
            _kDividerWidth,
            size.height,
          ),
          const .circular(_kDividerRadius),
        ),
        _dividerPaint,
      );
    } else if (right != null) {
      final dx = offset.dx + _leftWidth + _kDividerRadius + _kDividerDx;
      final dy = offset.dy + size.height / 2;
      context.canvas
        ..drawCircle(
          Offset(dx, dy - _kIndicatorSpacing),
          _kIndicatorRadius,
          indicatorPaint,
        )
        ..drawCircle(Offset(dx, dy), _kIndicatorRadius, indicatorPaint)
        ..drawCircle(
          Offset(dx, dy + _kIndicatorSpacing),
          _kIndicatorRadius,
          indicatorPaint,
        );
    }
  }

  bool _isDragging = false;
  late double _ratio = Pref.dynamicDetailRatioV2;
  late double _padding, _leftWidth, _contentWidth, _downDx;
  DoubleTapGestureRecognizer? _doubleTapGestureRecognizer;
  HorizontalDragGestureRecognizer? _horizontalDragGestureRecognizer;

  void _onDragStart(DragStartDetails details) {
    _isDragging = true;
    _downDx = details.localPosition.dx - _leftWidth;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _ratio = clampDouble(
      (details.localPosition.dx - _padding - _downDx) / _contentWidth,
      0.1,
      0.9,
    );
    markNeedsLayout();
  }

  void _onDragEnd(DragEndDetails details) {
    _isDragging = false;
    if (!_isHovering) _onExit();
    Pref.dynamicDetailRatioV2 = _ratio;
  }

  void _onDoubleTap() {
    Pref.dynamicDetailRatioV2 = _ratio = Pref.kDynDetailRatio;
    markNeedsLayout();
  }

  void _initGestureRecognizer() {
    _doubleTapGestureRecognizer ??= DoubleTapGestureRecognizer()
      ..onDoubleTap = _onDoubleTap;
    _horizontalDragGestureRecognizer ??= _HorizontalDragGestureRecognizer()
      ..onStart = _onDragStart
      ..onUpdate = _onDragUpdate
      ..onEnd = _onDragEnd;
  }

  void _disposeGestureRecognizer() {
    if (_doubleTapGestureRecognizer != null) {
      _doubleTapGestureRecognizer!
        ..onDoubleTap = null
        ..dispose();
      _doubleTapGestureRecognizer = null;
    }
    if (_horizontalDragGestureRecognizer != null) {
      _horizontalDragGestureRecognizer!
        ..onStart = null
        ..onUpdate = null
        ..onEnd = null
        ..dispose();
      _horizontalDragGestureRecognizer = null;
    }
  }

  @override
  void dispose() {
    _stopHoverTimer();
    _disposeGestureRecognizer();
    super.dispose();
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry<HitTestTarget> entry) {
    if (event is PointerDownEvent) {
      _doubleTapGestureRecognizer?.addPointer(event);
      _horizontalDragGestureRecognizer?.addPointer(event);
    }
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (size.contains(position)) {
      final hitTestSelf =
          _isDragging ||
          (position.dx > _leftWidth && position.dx < _leftWidth + _kSpacing);
      if (hitTestSelf) {
        result.add(BoxHitTestEntry(this, position));
        return true;
      }
      if (hitTestChildren(result, position: position)) {
        return true;
      }
    }
    return false;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final type in _DynLayoutType.values) {
      final child = childForSlot(type);
      if (child == null) continue;
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    return false;
  }

  bool _isHovering = false;
  Timer? _hoverTimer;
  void _startHoverTimer() {
    _hoverTimer ??= Timer(const Duration(milliseconds: 300), _onHover);
  }

  void _onHover() {
    if (!attached) return;
    _isHovering = true;
    markNeedsPaint();
  }

  void _stopHoverTimer() {
    _hoverTimer?.cancel();
    _hoverTimer = null;
  }

  @override
  MouseCursor get cursor => SystemMouseCursors.resizeColumn;

  @override
  PointerEnterEventListener? get onEnter => _onEnter;

  void _onEnter([_]) {
    _startHoverTimer();
  }

  @override
  PointerExitEventListener? get onExit => _onExit;

  void _onExit([_]) {
    _stopHoverTimer();
    _isHovering = false;
    markNeedsPaint();
  }

  @override
  bool get validForMouseTracker => _validForMouseTracker;
  bool _validForMouseTracker = true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _validForMouseTracker = true;
  }

  @override
  void detach() {
    _validForMouseTracker = false;
    super.detach();
  }
}

class DynRatioLayout extends SingleChildRenderObjectWidget {
  const DynRatioLayout({
    super.key,
    required Widget super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDynRatioLayout();
  }
}

class _RenderDynRatioLayout extends RenderProxyBox {
  Offset _offset = .zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;
    final childWidth = size.width / 4;
    child!.layout(
      BoxConstraints.tightFor(width: childWidth, height: 32),
    );
    _offset = Offset(size.width - childWidth - 16, 56);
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

class _HorizontalDragGestureRecognizer extends HorizontalDragGestureRecognizer {
  @override
  bool hasSufficientGlobalDistanceToAccept(pointerDeviceKind, deviceTouchSlop) {
    return globalDistanceMoved.abs() > kPrecisePointerHitSlop;
  }
}
