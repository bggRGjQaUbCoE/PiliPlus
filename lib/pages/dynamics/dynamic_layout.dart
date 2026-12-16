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
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

enum _DynamicType { tabbar, uplist, body }

const _kTabbarHeight = 45.0;
const _kUpListWidth = 64.0;
const _kUpListHeight = 76.0;

class DynamicLayout
    extends SlottedMultiChildRenderObjectWidget<_DynamicType, RenderBox> {
  const DynamicLayout({
    super.key,
    required this.type,
    required this.tabbar,
    required this.uplist,
    required this.body,
  });

  final UpPanelPosition type;
  final Widget tabbar;
  final Widget uplist;
  final Widget body;

  @override
  Iterable<_DynamicType> get slots => _DynamicType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .tabbar => tabbar,
    .uplist => uplist,
    .body => body,
  };

  @override
  _RenderDynamicLayout createRenderObject(BuildContext context) {
    return _RenderDynamicLayout(type: type);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDynamicLayout renderObject,
  ) {
    renderObject.type = type;
  }
}

class _RenderDynamicLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_DynamicType, RenderBox> {
  RenderBox get tabbar => childForSlot(.tabbar)!;
  RenderBox get uplist => childForSlot(.uplist)!;
  RenderBox get body => childForSlot(.body)!;

  _RenderDynamicLayout({
    required this._type,
  });

  UpPanelPosition _type;
  set type(UpPanelPosition value) {
    if (_type == value) return;
    _type = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;

    final tabbar = this.tabbar;
    final uplist = this.uplist;
    final body = this.body;

    tabbar.layout(
      BoxConstraints.tightFor(width: maxWidth, height: _kTabbarHeight),
    );
    setOffset(tabbar, .zero);

    switch (_type) {
      case .top:
        uplist.layout(
          BoxConstraints.tightFor(width: maxWidth, height: _kUpListHeight),
        );
        setOffset(uplist, const Offset(0.0, _kTabbarHeight));

        const bodyDy = _kTabbarHeight + _kUpListHeight;
        final bodyC = BoxConstraints.tightFor(
          width: maxWidth,
          height: maxHeight - bodyDy,
        );
        body.layout(bodyC);
        setOffset(body, const Offset(0.0, bodyDy));

      case .leftFixed:
        final remainHeight = maxHeight - _kTabbarHeight;

        uplist.layout(
          BoxConstraints.tightFor(width: _kUpListWidth, height: remainHeight),
        );
        setOffset(uplist, const Offset(0.0, _kTabbarHeight));

        final bodyC = BoxConstraints.tightFor(
          width: maxWidth - _kUpListWidth,
          height: remainHeight,
        );
        body.layout(bodyC);
        setOffset(body, const Offset(_kUpListWidth, _kTabbarHeight));

      case .rightFixed:
        final remainHeight = maxHeight - _kTabbarHeight;

        uplist.layout(
          BoxConstraints.tightFor(width: _kUpListWidth, height: remainHeight),
        );
        final bodyWidth = maxWidth - _kUpListWidth;
        setOffset(uplist, Offset(bodyWidth, _kTabbarHeight));

        final bodyC = BoxConstraints.tightFor(
          width: bodyWidth,
          height: remainHeight,
        );
        body.layout(bodyC);
        setOffset(body, const Offset(0.0, _kTabbarHeight));
      case UpPanelPosition.leftDrawer:
        // TODO: Handle this case.
        throw UnimplementedError();
      case UpPanelPosition.rightDrawer:
        // TODO: Handle this case.
        throw UnimplementedError();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox child) {
      context.paintChild(child, getOffset(child) + offset);
    }

    doPaint(tabbar);
    doPaint(uplist);
    doPaint(body);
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
