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
    show PanGestureRecognizer, HitTestTarget, HitTestEntry;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';

class DesktopHeader extends SingleChildRenderObjectWidget {
  const DesktopHeader({
    super.key,
    required this.onPanStart,
    required Widget super.child,
  });

  final VoidCallback? onPanStart;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDesktopHeader(onPanStart: onPanStart);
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
    this._onPanStart,
  });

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

  PanGestureRecognizer? _panGestureRecognizer;

  void _initGestureRecognizer() {
    _panGestureRecognizer ??= PanGestureRecognizer()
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
  bool hitTestSelf(Offset position) => _hitTestSelf;

  @override
  void dispose() {
    _onPanStart = null;
    _disposeGestureRecognizer();
    super.dispose();
  }
}
