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

part of '../dynamic_sliver_app_bar.dart';

typedef _LayoutCallback = void Function(double height);

class _SliverPinnedHeader extends SliverPersistentHeaderRenderObjectWidget {
  const _SliverPinnedHeader({
    required super.delegate,
    this.layoutCallback,
  });

  final _LayoutCallback? layoutCallback;

  @override
  _RenderSliverPinnedHeader createRenderObject(BuildContext context) {
    return _RenderSliverPinnedHeader(layoutCallback: layoutCallback);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSliverPinnedHeader renderObject,
  ) {
    renderObject.layoutCallback = layoutCallback;
  }
}

class _RenderSliverPinnedHeader extends RenderSliverPersistentHeader
    with RenderSliverPersistentHeaderForWidgetsMixin {
  _RenderSliverPinnedHeader({
    this.layoutCallback,
  });

  _LayoutCallback? layoutCallback;

  Size? _childSize;
  late Size _clipSize;

  bool _needsUpdateChild = true;

  @protected
  void updateChildIfNeeded(
    double scrollOffset, {
    double? childExtent,
    bool overlapsContent = false,
  }) {
    final double shrinkOffset = childExtent == null
        ? scrollOffset
        : math.min(scrollOffset, childExtent);
    final needsUpdate =
        _needsUpdateChild ||
        lastShrinkOffset != shrinkOffset ||
        lastOverlapsContent != overlapsContent;
    if (needsUpdate) {
      invokeLayoutCallback<SliverConstraints>((SliverConstraints constraints) {
        assert(constraints == this.constraints);
        updateChild(shrinkOffset, overlapsContent, childExtent: childExtent);
      });
      lastShrinkOffset = shrinkOffset;
      lastOverlapsContent = overlapsContent;
      _needsUpdateChild = false;
    }
  }

  void _layoutChild() {
    final lastChildSize = _childSize;
    child!.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    _childSize = Size(constraints.crossAxisExtent, child!.size.height);
    if (lastChildSize?.height != _childSize!.height) {
      layoutCallback?.call(_childSize!.height);
    }
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final bool overlapsContent = constraints.overlap > 0.0;

    if (_childSize == null) {
      updateChildIfNeeded(
        constraints.scrollOffset,
        overlapsContent: overlapsContent,
      );
      _layoutChild();
    } else {
      if (_childSize!.width == constraints.crossAxisExtent) {
        updateChildIfNeeded(
          constraints.scrollOffset,
          childExtent: _childSize!.height,
          overlapsContent: overlapsContent,
        );
        _layoutChild();
      } else {
        final lastHeight = _childSize!.height;
        _layoutChild();
        _needsUpdateChild =
            constraints.scrollOffset > 0 && lastHeight != _childSize!.height;
        updateChildIfNeeded(
          constraints.scrollOffset,
          childExtent: _childSize!.height,
          overlapsContent: overlapsContent,
        );
      }
    }
    final childExtent = child!.size.height;
    final double effectiveRemainingPaintExtent = math.max(
      0,
      constraints.remainingPaintExtent - constraints.overlap,
    );
    final double layoutExtent = clampDouble(
      childExtent - constraints.scrollOffset,
      0.0,
      effectiveRemainingPaintExtent,
    );
    final paintExtent = math.max(
      minExtent,
      math.min(
        childExtent - math.min(childExtent, constraints.scrollOffset),
        effectiveRemainingPaintExtent,
      ),
    );
    _clipSize = Size(constraints.crossAxisExtent, paintExtent);
    geometry = SliverGeometry(
      scrollExtent: childExtent,
      paintOrigin: constraints.overlap,
      paintExtent: paintExtent,
      layoutExtent: layoutExtent,
      maxPaintExtent: childExtent,
      maxScrollObstructionExtent: minExtent,
      cacheExtent: layoutExtent > 0.0
          ? -constraints.cacheOrigin + layoutExtent
          : layoutExtent,
      hasVisualOverflow: false,
    );
  }

  void _onPaint(PaintingContext context, Offset offset) {
    context.paintChild(child!, offset);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      offset & _clipSize,
      _onPaint,
      oldLayer: layer as ClipRectLayer?,
    );
  }

  @override
  double childMainAxisPosition(RenderBox child) => 0.0;
}
