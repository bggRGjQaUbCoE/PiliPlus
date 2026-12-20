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
import 'package:flutter/rendering.dart' show BoxHitTestResult, TransformLayer;
import 'package:flutter/widgets.dart';

enum _HeaderType {
  leading,
  title,
  subtitle,
  actions,
  subactions,
}

const _kSubtitleHeight = 18.0;

class HeaderLayout
    extends SlottedMultiChildRenderObjectWidget<_HeaderType, RenderBox> {
  const HeaderLayout({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.actions,
    this.subactions,
  });

  final Widget? leading;
  final Widget? title;
  final Widget? subtitle;
  final Widget actions;
  final Widget? subactions;

  @override
  Widget? childForSlot(_HeaderType slot) => switch (slot) {
    .leading => leading,
    .title => title,
    .subtitle => subtitle,
    .actions => actions,
    .subactions => subactions,
  };

  @override
  _RenderHeaderLayout createRenderObject(BuildContext context) {
    return _RenderHeaderLayout();
  }

  @override
  Iterable<_HeaderType> get slots => _HeaderType.values;
}

class _RenderHeaderLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_HeaderType, RenderBox> {
  RenderBox? get leading => childForSlot(.leading);
  RenderBox? get title => childForSlot(.title);
  RenderBox? get subtitle => childForSlot(.subtitle);
  RenderBox get actions => childForSlot(.actions)!;
  RenderBox? get subactions => childForSlot(.subactions);

  Matrix4? _transform;

  @override
  void performLayout() {
    _transform = null;
    final constraints = this.constraints;
    final looseC = constraints.loosen();
    final maxWidth = constraints.maxWidth;

    final actions = this.actions;
    final actionsSize = (actions..layout(looseC, parentUsesSize: true)).size;

    final Size leadingSize;
    final leading = this.leading;
    if (leading != null) {
      leadingSize = (leading..layout(looseC, parentUsesSize: true)).size;
    } else {
      leadingSize = .zero;
    }

    Size titleSize = .zero;

    final title = this.title;
    late final subtitle = this.subtitle;
    if (title != null) {
      if (subtitle != null) {
        subtitle.layout(
          const BoxConstraints.tightFor(height: _kSubtitleHeight),
        );
      }

      final titleC = BoxConstraints.tightFor(
        width: math.max(0.0, maxWidth - actionsSize.width - leadingSize.width),
      );
      titleSize = (title..layout(titleC, parentUsesSize: true)).size;
    }

    final Size subactionsSize;
    final subactions = this.subactions;
    if (subactions != null) {
      subactionsSize = (subactions..layout(looseC, parentUsesSize: true)).size;
    } else {
      subactionsSize = .zero;
    }

    // setOffset
    final actionsHeight = actionsSize.height;

    if (leading != null) {
      setOffset(
        leading,
        Offset(0.0, (actionsHeight - leadingSize.height) / 2),
      );
    }
    if (title != null) {
      final height = subtitle != null
          ? titleSize.height + _kSubtitleHeight
          : titleSize.height;
      final titleDy = (actionsHeight - height) / 2;
      setOffset(
        title,
        Offset(leadingSize.width, titleDy),
      );
      if (subtitle != null) {
        setOffset(
          subtitle,
          Offset(leadingSize.width, titleDy + titleSize.height),
        );
      }

      setOffset(
        actions,
        Offset(
          math.max(
            leadingSize.width + titleSize.width,
            maxWidth - actionsSize.width,
          ),
          0.0,
        ),
      );
    } else {
      final totalWidth = leadingSize.width + actionsSize.width;
      if (totalWidth <= maxWidth) {
        setOffset(actions, Offset(maxWidth - actionsSize.width, 0.0));
      } else {
        final scale = maxWidth / totalWidth;
        _transform = Matrix4.identity()
          ..translateByDouble(0.0, actionsHeight * (1 - scale) / 2, 0.0, 1.0)
          ..scaleByDouble(scale, scale, scale, 1.0);
        setOffset(actions, Offset(leadingSize.width, 0.0));
      }
    }

    if (subactions != null) {
      setOffset(
        subactions,
        Offset(maxWidth - subactionsSize.width, actionsHeight),
      );
    }

    size = constraints.constrainDimensions(
      maxWidth,
      actionsHeight + subactionsSize.height,
    );
  }

  void _onPaint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(subactions);
    doPaint(actions);
    doPaint(subtitle);
    doPaint(title);
    doPaint(leading);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_transform != null) {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform!,
        _onPaint,
        oldLayer: layer as TransformLayer?,
      );
    } else {
      _onPaint(context, offset);
      layer = null;
    }
  }

  bool _onHitTest(BoxHitTestResult result, {required Offset position}) {
    if (onHitTest(actions, result, position: position)) {
      return true;
    }
    final leading = this.leading;
    if (leading != null && onHitTest(leading, result, position: position)) {
      return true;
    }
    final subactions = this.subactions;
    if (subactions != null &&
        onHitTest(subactions, result, position: position)) {
      return true;
    }
    final subtitle = this.subtitle;
    if (subtitle != null && onHitTest(subtitle, result, position: position)) {
      return true;
    }
    return false;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_transform != null) {
      return result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) {
          return _onHitTest(result, position: position);
        },
      );
    } else {
      return _onHitTest(result, position: position);
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final Offset offset = getOffset(child);
    if (_transform != null) {
      transform
        ..translateByDouble(offset.dx * _transform!.storage[0], offset.dy, 0, 1)
        ..multiply(_transform!);
    } else {
      transform.translateByDouble(offset.dx, offset.dy, 0, 1);
    }
  }
}
