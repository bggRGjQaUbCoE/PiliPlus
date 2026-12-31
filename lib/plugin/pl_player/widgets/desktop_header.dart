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

import 'package:flutter/gestures.dart'
    show
        PanGestureRecognizer,
        HitTestTarget,
        HitTestEntry,
        PointerDeviceKind,
        computeHitSlop;
import 'package:flutter/rendering.dart'
    show RenderProxyBox, BoxHitTestResult, BoxHitTestEntry;
import 'package:flutter/widgets.dart';

class DesktopHeader extends SingleChildRenderObjectWidget {
  const DesktopHeader({
    super.key,
    required this.onPanStart,
    this.headerHeight = .infinity,
    required Widget super.child,
  });

  final double headerHeight;
  final VoidCallback? onPanStart;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDesktopHeader(
      headerHeight: headerHeight,
      onPanStart: onPanStart,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDesktopHeader renderObject,
  ) {
    renderObject.onPanStart = onPanStart;
  }
}

class _RenderDesktopHeader extends RenderProxyBox {
  _RenderDesktopHeader({
    required this._headerHeight,
    this._onPanStart,
  }) {
    if (_hitTestSelf = _onPanStart != null) {
      _initGestureRecognizer();
    }
  }

  final double _headerHeight;

  bool _hitTestSelf = false;
  VoidCallback? _onPanStart;
  set onPanStart(VoidCallback? value) {
    if (_onPanStart == value) return;
    _onPanStart = value;
    if (_hitTestSelf = value != null) {
      _initGestureRecognizer();
    } else {
      _disposeGestureRecognizer();
    }
  }

  void _handleOnPanStart([_]) {
    _onPanStart?.call();
  }

  _PanGestureRecognizer? _panGestureRecognizer;

  void _initGestureRecognizer() {
    _panGestureRecognizer ??= _PanGestureRecognizer(headerHeight: _headerHeight)
      ..onStart = _handleOnPanStart;
  }

  void _disposeGestureRecognizer() {
    _panGestureRecognizer
      ?..onStart = null
      ..dispose();
    _panGestureRecognizer = null;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry<HitTestTarget> entry) {
    if (event is PointerDownEvent) {
      _panGestureRecognizer?.addPointer(event);
    }
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (size.contains(position)) {
      final hitTestSelf = this.hitTestSelf(position);
      if (hitTestSelf) {
        result.add(BoxHitTestEntry(this, position));
      }
      if (hitTestChildren(result, position: position)) {
        return true;
      }
      return hitTestSelf;
    }
    return false;
  }

  @override
  bool hitTestSelf(Offset position) =>
      _hitTestSelf && position.dy < _headerHeight;

  @override
  void dispose() {
    _onPanStart = null;
    _disposeGestureRecognizer();
    super.dispose();
  }
}

class _PanGestureRecognizer extends PanGestureRecognizer {
  _PanGestureRecognizer({
    required this._headerHeight,
  });

  final double _headerHeight;

  @override
  bool isPointerAllowed(PointerEvent event) {
    return event.localPosition.dy < _headerHeight &&
        super.isPointerAllowed(event as PointerDownEvent);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    return globalDistanceMoved.abs() >
        computeHitSlop(pointerDeviceKind, gestureSettings);
  }
}
