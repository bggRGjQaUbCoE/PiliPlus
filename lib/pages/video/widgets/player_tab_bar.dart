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

import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _kTabBarHeight = 45.0;

const _kSendBtnWidth = 56.0;
const _kSendBtnHeight = 32.0;
const _kSendBtnDy = (_kTabBarHeight - _kSendBtnHeight) / 2;

const _kDmBtnSize = 38.0;

const _kPaddingRight = 14.0;

enum _VideoCoverType { tabbar, sendBtn, dmBtn }

class PlayerTabBarLayout
    extends SlottedMultiChildRenderObjectWidget<_VideoCoverType, RenderBox> {
  const PlayerTabBarLayout({
    super.key,
    required this.tabsLength,
    required this.dividerColor,
    required this.tabbar,
    required this.sendBtn,
    required this.dmBtn,
  });

  final int tabsLength;
  final Color dividerColor;

  final Widget? tabbar;
  final Widget sendBtn;
  final Widget dmBtn;

  @override
  Iterable<_VideoCoverType> get slots => _VideoCoverType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .tabbar => tabbar,
    .sendBtn => sendBtn,
    .dmBtn => dmBtn,
  };

  @override
  _RenderPlayerTabBarLayout createRenderObject(BuildContext context) {
    return _RenderPlayerTabBarLayout(
      tabsLength: tabsLength,
      dividerColor: dividerColor,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPlayerTabBarLayout renderObject,
  ) {
    renderObject
      ..dividerColor = dividerColor
      ..tabsLength = tabsLength;
  }
}

class _RenderPlayerTabBarLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_VideoCoverType, RenderBox> {
  RenderBox? get tabbar => childForSlot(.tabbar);
  RenderBox get sendBtn => childForSlot(.sendBtn)!;
  RenderBox get dmBtn => childForSlot(.dmBtn)!;

  _RenderPlayerTabBarLayout({
    required this._tabsLength,
    required this._dividerColor,
  }) : _paint = Paint()
         ..color = _dividerColor
         ..strokeWidth = 1;

  int _tabsLength;
  set tabsLength(int value) {
    if (_tabsLength == value) return;
    _tabsLength = value;
    markNeedsLayout();
  }

  Color _dividerColor;
  final Paint _paint;
  set dividerColor(Color value) {
    if (_dividerColor == value) return;
    _dividerColor = value;
    _paint.color = value;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;

    final isCompact = maxWidth < 260.0;
    final dmBtnSize = isCompact ? 34.0 : _kDmBtnSize;
    final paddingRight = isCompact ? 6.0 : _kPaddingRight;
    final sendBtnWidth = isCompact ? 34.0 : _kSendBtnWidth;

    final dmBtn = this.dmBtn
      ..layout(BoxConstraints.tightFor(width: dmBtnSize, height: dmBtnSize));
    var dx = maxWidth - dmBtnSize - paddingRight;
    setOffset(dmBtn, Offset(dx, (_kTabBarHeight - dmBtnSize) / 2));

    final sendBtn = this.sendBtn
      ..layout(
        BoxConstraints.tightFor(width: sendBtnWidth, height: _kSendBtnHeight),
      );
    dx -= sendBtnWidth;
    setOffset(sendBtn, Offset(dx, _kSendBtnDy));

    final tabbar = this.tabbar;
    if (tabbar != null) {
      final tabbarWidth = math.max(0.0, math.min(dx, 96.0 * _tabsLength));
      tabbar.layout(
        BoxConstraints.tightFor(width: tabbarWidth, height: _kTabBarHeight),
      );
      setOffset(tabbar, .zero);
    }

    size = constraints.constrainDimensions(maxWidth, _kTabBarHeight);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final size = this.size;
    final dy = offset.dy + size.height - 0.5;
    context.canvas.drawLine(
      Offset(offset.dx, dy),
      Offset(offset.dx + size.width, dy),
      _paint,
    );

    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(tabbar);
    doPaint(sendBtn);
    doPaint(dmBtn);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children) {
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    return false;
  }

  @override
  bool hitTestSelf(Offset position) => true;
}
