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

import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _scPadding = 25.0;

enum _LivePlayerType { sc, player }

class LivePlayerLayout
    extends SlottedMultiChildRenderObjectWidget<_LivePlayerType, RenderBox> {
  const LivePlayerLayout({
    super.key,
    this.sc,
    required this.scWidth,
    required this.padding,
    required this.player,
  });

  final Widget? sc;
  final double scWidth;
  final double padding;
  final Widget player;

  @override
  Widget? childForSlot(_LivePlayerType slot) => switch (slot) {
    .sc => sc,
    .player => player,
  };

  @override
  _RenderLivePlayerLayout createRenderObject(BuildContext context) {
    return _RenderLivePlayerLayout(scWidth: scWidth, padding: padding);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLivePlayerLayout renderObject,
  ) {
    renderObject.padding = padding;
  }

  @override
  Iterable<_LivePlayerType> get slots => _LivePlayerType.values;
}

class _RenderLivePlayerLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_LivePlayerType, RenderBox> {
  RenderBox? get sc => childForSlot(.sc);
  RenderBox get player => childForSlot(.player)!;

  _RenderLivePlayerLayout({
    required this.scWidth,
    required this._padding,
  });

  final double scWidth;

  double _padding;
  set padding(double value) {
    if (_padding == value) return;
    _padding = value;
    final sc = this.sc;
    if (sc != null) {
      _layoutSc(sc);
      markNeedsPaint();
    }
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;

    final player = this.player..layout(constraints);
    setOffset(player, .zero);

    final sc = this.sc;
    if (sc != null) _layoutSc(sc);
  }

  void _layoutSc(RenderBox sc) {
    final scSize =
        (sc..layout(
              BoxConstraints.tightFor(width: scWidth),
              parentUsesSize: true,
            ))
            .size;
    setOffset(
      sc,
      Offset(
        _scPadding + _padding,
        size.height - scSize.height - _scPadding,
      ),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(player);
    doPaint(sc);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final type in _LivePlayerType.values) {
      final child = childForSlot(type);
      if (child == null) continue;
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    return false;
  }
}
