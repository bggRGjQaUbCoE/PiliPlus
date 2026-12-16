import 'package:flutter/rendering.dart'
    show Offset, RenderBox, BoxParentData, BoxHitTestResult;
import 'package:material_ui/material_ui.dart'
    show SlottedContainerRenderObjectMixin;

Offset getOffset(RenderBox child) {
  return (child.parentData as BoxParentData).offset;
}

void setOffset(RenderBox child, Offset offset) {
  (child.parentData as BoxParentData).offset = offset;
}

mixin SlottedLayoutMixin<SlotType>
    on RenderBox, SlottedContainerRenderObjectMixin<SlotType, RenderBox> {
  Iterable<SlotType> get slots;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final type in slots) {
      final child = childForSlot(type);
      if (child == null) continue;
      final bool isHit = onHitTest(child, result, position: position);
      if (isHit) {
        return true;
      }
    }
    return false;
  }
}

bool onHitTest(
  RenderBox child,
  BoxHitTestResult result, {
  required Offset position,
}) {
  return result.addWithPaintOffset(
    offset: getOffset(child),
    position: position,
    hitTest: (result, transformed) =>
        child.hitTest(result, position: transformed),
  );
}
