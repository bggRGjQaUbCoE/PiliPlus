import 'package:flutter/rendering.dart'
    show
        ContainerRenderObjectMixin,
        MultiChildLayoutParentData,
        RenderBoxContainerDefaultsMixin,
        BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _kItemWidth = 80.0;

class MineItemLayout extends MultiChildRenderObjectWidget {
  const MineItemLayout({
    super.key,
    required super.children,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderMineItemLayout();
  }
}

class _RenderMineItemLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MultiChildLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MultiChildLayoutParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MultiChildLayoutParentData) {
      child.parentData = MultiChildLayoutParentData();
    }
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final expectedWidth = childCount * _kItemWidth;

    final double spacing;
    final double itemWidth;
    if (expectedWidth <= maxWidth) {
      itemWidth = _kItemWidth;
      spacing = (maxWidth - expectedWidth) / (childCount + 1);
    } else {
      itemWidth = maxWidth / childCount;
      spacing = 0.0;
    }

    int index = 0;
    var child = firstChild;
    final childC = BoxConstraints.tightFor(width: itemWidth, height: itemWidth);
    while (child != null) {
      child.layout(childC);
      final parentData = (child.parentData as MultiChildLayoutParentData)
        ..offset = Offset(
          (index + 1) * spacing + index * itemWidth,
          0.0,
        );
      child = parentData.nextSibling;
      index++;
    }

    size = constraints.constrainDimensions(maxWidth, itemWidth);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
