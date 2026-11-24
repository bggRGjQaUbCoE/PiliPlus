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
import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

enum _AudioLayoutType { left, right }

class AudioLayout
    extends SlottedMultiChildRenderObjectWidget<_AudioLayoutType, RenderBox> {
  const AudioLayout({
    super.key,
    required this.left,
    required this.right,
  });

  final Widget left;
  final Widget right;

  @override
  Widget? childForSlot(_AudioLayoutType slot) => switch (slot) {
    .left => left,
    .right => right,
  };

  @override
  _RenderAudioLayout createRenderObject(BuildContext context) {
    return _RenderAudioLayout();
  }

  @override
  Iterable<_AudioLayoutType> get slots => _AudioLayoutType.values;
}

class _RenderAudioLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_AudioLayoutType, RenderBox> {
  RenderBox get left => childForSlot(.left)!;
  RenderBox get right => childForSlot(.right)!;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;
    final looseC = constraints.loosen();
    final isPortrait = size.isPortrait;

    final left = this.left;
    final right = this.right;
    if (isPortrait) {
      const padding = 10.0;
      final rightSize = (right..layout(looseC, parentUsesSize: true)).size;
      final lefHeight = maxHeight - rightSize.height;
      setOffset(right, Offset(0.0, lefHeight));

      left.layout(
        BoxConstraints.tightFor(width: maxWidth, height: lefHeight - padding),
      );
      setOffset(left, .zero);
    } else {
      final childWidth = maxWidth / 2;

      left.layout(
        BoxConstraints.tightFor(width: childWidth, height: maxHeight),
      );
      setOffset(left, .zero);

      final rightSize =
          (right..layout(
                BoxConstraints(maxWidth: childWidth, maxHeight: maxHeight),
                parentUsesSize: true,
              ))
              .size;
      setOffset(right, Offset(childWidth, (maxHeight - rightSize.height) / 2));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox child) {
      context.paintChild(child, getOffset(child) + offset);
    }

    doPaint(left);
    doPaint(right);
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
