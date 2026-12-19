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

enum _ScaffoldType { appBar, body }

class VideoVLayout
    extends SlottedMultiChildRenderObjectWidget<_ScaffoldType, RenderBox> {
  const VideoVLayout({
    super.key,
    this.appBar,
    required this.body,

    required this.padding,
    required this.isFullScreen,
  });

  final Widget? appBar;
  final Widget body;

  final EdgeInsets padding;
  final bool isFullScreen;

  @override
  Iterable<_ScaffoldType> get slots => _ScaffoldType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .appBar => appBar,
    .body => body,
  };

  @override
  _RenderVideoVLayout createRenderObject(BuildContext context) {
    return _RenderVideoVLayout(
      padding: padding,
      isFullScreen: isFullScreen,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVideoVLayout renderObject,
  ) {
    renderObject
      ..padding = padding
      ..isFullScreen = isFullScreen;
  }
}

class _RenderVideoVLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_ScaffoldType, RenderBox> {
  RenderBox? get appBar => childForSlot(.appBar);
  RenderBox get body => childForSlot(.body)!;

  _RenderVideoVLayout({
    required this._padding,
    required this._isFullScreen,
  });

  EdgeInsets _padding;
  EdgeInsets get padding => _padding;
  set padding(EdgeInsets value) {
    if (_padding == value) return;
    _padding = value;
    markNeedsLayout();
  }

  bool _isFullScreen;
  bool get isFullScreen => _isFullScreen;
  set isFullScreen(bool value) {
    if (_isFullScreen == value) return;
    _isFullScreen = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    size = constraints.biggest;

    final Offset bodyOffset;
    final BoxConstraints bodyConstraints;

    final appBar = this.appBar;
    if (appBar != null) {
      final appBarSize = Size(
        maxWidth,
        isFullScreen
            ? size.isPortrait
                  ? padding.top
                  : 0.0
            : padding.top,
      );
      appBar.layout(BoxConstraints.tight(appBarSize));
      setOffset(appBar, .zero);

      bodyOffset = Offset(0, appBarSize.height);
      bodyConstraints = BoxConstraints.tightFor(
        width: constraints.maxWidth,
        height: constraints.maxHeight - appBarSize.height,
      );
    } else {
      bodyOffset = .zero;
      bodyConstraints = constraints;
    }

    final body = this.body..layout(bodyConstraints);
    setOffset(body, bodyOffset);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(body);
    doPaint(appBar);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return onHitTest(body, result, position: position);
  }
}
