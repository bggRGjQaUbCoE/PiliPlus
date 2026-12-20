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
import 'package:flutter/rendering.dart' show ChildLayoutHelper;
import 'package:material_ui/material_ui.dart';

enum IntroType { playlist, body }

class IntroLayout
    extends SlottedMultiChildRenderObjectWidget<IntroType, RenderBox> {
  const IntroLayout({
    super.key,
    this.playlist,
    required this.body,
  });

  final Widget? playlist;
  final Widget body;

  @override
  Iterable<IntroType> get slots => IntroType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .playlist => playlist,
    .body => body,
  };

  @override
  SlottedContainerRenderObjectMixin<IntroType, RenderBox> createRenderObject(
    BuildContext context,
  ) {
    return RenderIntroLayout();
  }
}

class RenderIntroLayout extends RenderBox
    with
        SlottedContainerRenderObjectMixin<IntroType, RenderBox>,
        SlottedLayoutMixin {
  RenderBox? get playlist => childForSlot(.playlist);
  RenderBox get body => childForSlot(.body)!;

  @override
  Iterable<IntroType> get slots => IntroType.values;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;

    final body = this.body..layout(constraints);
    setOffset(body, .zero);

    final playlist = this.playlist;
    if (playlist != null) {
      final playlistSize = ChildLayoutHelper.layoutChild(
        playlist,
        constraints.loosen(),
      );
      setOffset(
        playlist,
        Offset(
          (constraints.maxWidth - playlistSize.width) / 2,
          constraints.maxHeight - playlistSize.height,
        ),
      );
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
    doPaint(playlist);
  }
}
