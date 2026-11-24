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

import 'package:PiliPlus/common/widgets/slotted_layout_helper.dart';
import 'package:flutter/rendering.dart' show RenderBox, ChildLayoutHelper;
import 'package:material_ui/material_ui.dart';

enum BottomSheetType { bottomSheet, body }

class BottomSheetLayout
    extends SlottedMultiChildRenderObjectWidget<BottomSheetType, RenderBox> {
  const BottomSheetLayout({
    super.key,
    this.bottomSheet,
    required this.body,
  });

  final Widget? bottomSheet;
  final Widget body;

  @override
  Iterable<BottomSheetType> get slots => BottomSheetType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .bottomSheet => bottomSheet,
    .body => body,
  };

  @override
  SlottedContainerRenderObjectMixin<BottomSheetType, RenderBox>
  createRenderObject(
    BuildContext context,
  ) {
    return _RenderScaffoldLayout();
  }
}

class _RenderScaffoldLayout extends RenderBox
    with
        SlottedContainerRenderObjectMixin<BottomSheetType, RenderBox>,
        SlottedLayoutMixin {
  RenderBox? get bottomSheet => childForSlot(.bottomSheet);
  RenderBox get body => childForSlot(.body)!;

  @override
  Iterable<BottomSheetType> get slots => BottomSheetType.values;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;

    final childConstraints = constraints.loosen();
    final body = this.body..layout(childConstraints);
    setOffset(body, .zero);

    final bottomSheet = this.bottomSheet;
    if (bottomSheet != null) {
      final size = ChildLayoutHelper.layoutChild(bottomSheet, childConstraints);
      setOffset(bottomSheet, Offset(0, constraints.maxHeight - size.height));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(body);
    doPaint(bottomSheet);
  }
}
