import 'package:flutter/rendering.dart'
    show RenderSliverConstrainedCrossAxis, SliverHitTestResult, RenderSliver;
import 'package:material_ui/material_ui.dart';

class CenteredSliverConstrainedCrossAxis extends SliverConstrainedCrossAxis {
  const CenteredSliverConstrainedCrossAxis({
    super.key,
    this.callback,
    required super.maxExtent,
    required super.sliver,
  });

  final ValueChanged<bool>? callback;

  @override
  Widget build(BuildContext context) {
    return SliverZeroFlexParentDataWidget(
      sliver: _CenteredSliverConstrainedCrossAxis(
        callback: callback,
        maxExtent: maxExtent,
        sliver: sliver,
      ),
    );
  }
}

class _CenteredSliverConstrainedCrossAxis extends SliverConstrainedCrossAxis_ {
  const _CenteredSliverConstrainedCrossAxis({
    this.callback,
    required super.maxExtent,
    required super.sliver,
  });

  final ValueChanged<bool>? callback;

  @override
  CenteredRenderSliverConstrainedCrossAxis createRenderObject(
    BuildContext context,
  ) {
    return CenteredRenderSliverConstrainedCrossAxis(
      callback: callback,
      maxExtent: maxExtent,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    CenteredRenderSliverConstrainedCrossAxis renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    renderObject.callback = callback;
  }
}

class CenteredRenderSliverConstrainedCrossAxis
    extends RenderSliverConstrainedCrossAxis {
  CenteredRenderSliverConstrainedCrossAxis({
    this.callback,
    required super.maxExtent,
  });

  Offset _offset = .zero;

  ValueChanged<bool>? callback;

  @override
  void performLayout() {
    super.performLayout();
    if (constraints.crossAxisExtent > maxExtent) {
      _offset = Offset((constraints.crossAxisExtent - maxExtent) / 2, 0.0);
      callback?.call(true);
    } else {
      _offset = .zero;
      callback?.call(false);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset + _offset);
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    return super.hitTestChildren(
      result,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition - _offset.dx,
    );
  }

  @override
  void applyPaintTransform(RenderSliver child, Matrix4 transform) {
    if (_offset.dx != 0) {
      transform.translateByDouble(_offset.dx, 0.0, 0.0, 1.0);
    }
    super.applyPaintTransform(child, transform);
  }
}
