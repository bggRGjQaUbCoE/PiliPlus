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
import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        RenderSliverToBoxAdapter,
        SliverConstraints,
        SliverGeometry;
import 'package:flutter/widgets.dart';

enum _IntroType { user, body, actions, season, part }

const _kUserSpacing = 10.0;
const _kActionsSpacing = 8.0;

class UgcIntroLayout
    extends SlottedMultiChildRenderObjectWidget<_IntroType, RenderBox> {
  const UgcIntroLayout({
    super.key,
    required this.isPortrait,
    required this.user,
    required this.body,
    required this.actions,
    required this.season,
    required this.part,
  });

  final bool isPortrait;

  final Widget user;
  final Widget body;
  final Widget actions;
  final Widget? season;
  final Widget? part;

  @override
  Iterable<_IntroType> get slots => _IntroType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .user => user,
    .body => body,
    .actions => actions,
    .season => season,
    .part => part,
  };

  @override
  _RenderUgcIntroLayout createRenderObject(BuildContext context) {
    return _RenderUgcIntroLayout(isPortrait: isPortrait);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderUgcIntroLayout renderObject,
  ) {
    renderObject.isPortrait = isPortrait;
  }
}

class _RenderUgcIntroLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_IntroType, RenderBox> {
  RenderBox get user => childForSlot(.user)!;
  RenderBox get body => childForSlot(.body)!;
  RenderBox get actions => childForSlot(.actions)!;
  RenderBox? get season => childForSlot(.season);
  RenderBox? get part => childForSlot(.part);

  _RenderUgcIntroLayout({
    required this._isPortrait,
  });

  bool _isPortrait;
  set isPortrait(bool value) {
    if (_isPortrait == value) return;
    _isPortrait = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints as _UgcIntroBoxConstraints;
    final maxWidth = constraints.maxWidth;
    final looseC = constraints.loosen();

    final user = this.user;
    final body = this.body;
    final actions = this.actions;
    final season = this.season;
    final part = this.part;

    final isHorizontal = !_isPortrait && !constraints.isPortrait;

    double dy = 0.0;

    if (isHorizontal) {
      final userWidth = (maxWidth - _kUserSpacing) / 2;
      final userC = BoxConstraints.tightFor(width: userWidth);
      final userSize = (user..layout(userC, parentUsesSize: true)).size;

      final actionsSize = (actions..layout(userC, parentUsesSize: true)).size;
      dy += math.max(userSize.height, actionsSize.height);
      setOffset(user, Offset(0.0, (dy - userSize.height) / 2));
      setOffset(
        actions,
        Offset(userWidth + _kUserSpacing, (dy - actionsSize.height) / 2),
      );
    } else {
      final userSize = (user..layout(looseC, parentUsesSize: true)).size;
      setOffset(user, .zero);
      dy += userSize.height;
    }

    final bodySize = (body..layout(looseC, parentUsesSize: true)).size;
    setOffset(body, Offset(0.0, dy));
    dy += bodySize.height;

    if (!isHorizontal) {
      final actionsSize = (actions..layout(looseC, parentUsesSize: true)).size;
      dy += _kActionsSpacing;
      setOffset(actions, Offset(0.0, dy));
      dy += actionsSize.height;
    }

    if (season != null) {
      final seasonSize = (season..layout(looseC, parentUsesSize: true)).size;
      setOffset(season, Offset(0.0, dy));
      dy += seasonSize.height;
    }

    if (part != null) {
      final partSize = (part..layout(looseC, parentUsesSize: true)).size;
      setOffset(part, Offset(0.0, dy));
      dy += partSize.height;
    }

    size = constraints.constrainDimensions(maxWidth, dy);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(user);
    doPaint(body);
    doPaint(actions);
    doPaint(season);
    doPaint(part);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children) {
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    return false;
  }
}

class SliverUgcIntro extends SliverToBoxAdapter {
  const SliverUgcIntro({
    super.key,
    required Widget super.child,
  });

  @override
  _RenderSliverUgcIntro createRenderObject(BuildContext context) {
    return _RenderSliverUgcIntro();
  }
}

class _RenderSliverUgcIntro extends RenderSliverToBoxAdapter {
  @override
  void performLayout() {
    final SliverConstraints constraints = this.constraints;
    child!.layout(
      _UgcIntroBoxConstraints(
        minWidth: constraints.crossAxisExtent,
        maxWidth: constraints.crossAxisExtent,
        minHeight: 0.0,
        maxHeight: .infinity,
        isPortrait: constraints.isPortrait,
      ),
      parentUsesSize: true,
    );
    final double childExtent = child!.size.height;
    final double paintedChildSize = calculatePaintOffset(
      constraints,
      from: 0.0,
      to: childExtent,
    );
    final double cacheExtent = calculateCacheOffset(
      constraints,
      from: 0.0,
      to: childExtent,
    );

    geometry = SliverGeometry(
      scrollExtent: childExtent,
      paintExtent: paintedChildSize,
      cacheExtent: cacheExtent,
      maxPaintExtent: childExtent,
      hitTestExtent: paintedChildSize,
      hasVisualOverflow:
          childExtent > constraints.remainingPaintExtent ||
          constraints.scrollOffset > 0.0,
    );
    setChildParentData(child!, constraints, geometry!);
  }
}

class _UgcIntroBoxConstraints extends BoxConstraints {
  const _UgcIntroBoxConstraints({
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    required this.isPortrait,
  });

  final bool isPortrait;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other.runtimeType != runtimeType) {
      return false;
    }
    return other is _UgcIntroBoxConstraints &&
        other.isPortrait == isPortrait &&
        other.minWidth == minWidth &&
        other.maxWidth == maxWidth &&
        other.minHeight == minHeight &&
        other.maxHeight == maxHeight;
  }

  @override
  int get hashCode =>
      Object.hash(isPortrait, minWidth, maxWidth, minHeight, maxHeight);

  @override
  String toString() {
    return '_UgcIntroBoxConstraints(isPortrait=$isPortrait), ${super.toString()}';
  }
}
