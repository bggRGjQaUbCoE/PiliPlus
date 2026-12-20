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
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

enum _DynBlockedType {
  button,
  subtitle,
  title,
  icon,
  background,
}

const _kPadding = 12.0;
const _kPaddingS = _kPadding * 2;
const _kBorderSide = BorderSide(width: 0.8);

class DynBlockedLayout
    extends SlottedMultiChildRenderObjectWidget<_DynBlockedType, RenderBox> {
  const DynBlockedLayout({
    super.key,
    required this.blockedType,
    required this.backgroundColor,
    required this.background,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.button,
  });

  final int? blockedType;
  final Color backgroundColor;
  final Widget? background;
  final Widget? icon;
  final Widget? title;
  final Widget? subtitle;
  final Widget? button;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .button => button,
    .subtitle => subtitle,
    .title => title,
    .icon => icon,
    .background => background,
  };

  @override
  _RenderDynBlockedLayout createRenderObject(BuildContext context) {
    return _RenderDynBlockedLayout(
      blockedType: blockedType,
      backgroundColor: backgroundColor,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDynBlockedLayout renderObject,
  ) {
    renderObject.backgroundColor = backgroundColor;
  }

  @override
  Iterable<_DynBlockedType> get slots => _DynBlockedType.values;
}

class _RenderDynBlockedLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_DynBlockedType, RenderBox> {
  RenderBox? get background => childForSlot(.background);
  RenderBox? get icon => childForSlot(.icon);
  RenderBox? get title => childForSlot(.title);
  RenderBox? get subtitle => childForSlot(.subtitle);
  RenderBox? get button => childForSlot(.button);

  _RenderDynBlockedLayout({
    required this.blockedType,
    required this._backgroundColor,
  });

  final int? blockedType;

  Color _backgroundColor;
  set backgroundColor(Color value) {
    if (_backgroundColor == value) return;
    _backgroundColor = value;
    if (background != null) markNeedsPaint();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final looseC = constraints.loosen();
    double maxWidth = constraints.maxWidth;

    switch (blockedType) {
      case 1:
        const subtitleSpacing = 5.0;
        const buttonSpacing = 8.0;

        maxWidth = maxWidth <= 255.0
            ? maxWidth
            : math.min(400.0, maxWidth * 0.8);

        final background = this.background;
        if (background != null) {
          background.layout(
            BoxConstraints.tightFor(width: maxWidth, height: maxWidth),
          );
          setOffset(background, .zero);
        }

        double height = 0.0;

        final icon = this.icon;
        Size iconSize = .zero;
        if (icon != null) {
          final iconDimension = math.max(40.0, maxWidth / 7.0);
          height += iconDimension;
          iconSize = Size.square(iconDimension);
          icon.layout(BoxConstraints.tight(iconSize));
        }

        final subtitle = this.subtitle;
        Size subtitleSize = .zero;
        late final subtitleC = BoxConstraints(maxWidth: maxWidth - _kPaddingS);
        if (subtitle != null) {
          subtitleSize =
              (subtitle..layout(subtitleC, parentUsesSize: true)).size;
          height += subtitleSize.height + subtitleSpacing;
        }

        final button = this.button;
        Size buttonSize = .zero;
        if (button != null) {
          buttonSize = (button..layout(looseC, parentUsesSize: true)).size;
          height += buttonSize.height + buttonSpacing;
        }

        double dy = (maxWidth - height) / 2;
        if (icon != null) {
          setOffset(
            icon,
            Offset((maxWidth - iconSize.width) / 2, dy),
          );
          dy += iconSize.height;
        }

        if (subtitle != null) {
          dy += subtitleSpacing;
          setOffset(
            subtitle,
            Offset((maxWidth - subtitleSize.width) / 2, dy),
          );
          dy += subtitleSize.height;
        }

        if (button != null) {
          dy += buttonSpacing;
          setOffset(
            button,
            Offset((maxWidth - buttonSize.width) / 2, dy),
          );
        }

        size = constraints.constrainDimensions(maxWidth, maxWidth);

      default:
        const spacing = 8.0;
        const subtitleSpacing = 2.0;
        const iconDimension = 42.0;

        double titleWidth = maxWidth - _kPaddingS;

        final icon = this.icon;
        Size iconSize = .zero;
        if (icon != null) {
          iconSize = const Size.square(iconDimension);
          icon.layout(BoxConstraints.tight(iconSize));
          titleWidth -= iconDimension + spacing;
        }

        final button = this.button;
        Size buttonSize = .zero;
        if (button != null) {
          buttonSize = (button..layout(looseC, parentUsesSize: true)).size;
          titleWidth -= buttonSize.width + spacing;
        }

        final title = this.title;
        Size titleSize = .zero;
        final titlesC = BoxConstraints.tightFor(width: titleWidth);
        if (title != null) {
          titleSize = (title..layout(titlesC, parentUsesSize: true)).size;
        }

        final subtitle = this.subtitle;
        Size subtitleSize = .zero;
        if (subtitle != null) {
          subtitleSize = (subtitle..layout(titlesC, parentUsesSize: true)).size;
        }

        final titlesHeight = subtitle == null
            ? titleSize.height
            : titleSize.height + subtitleSize.height + subtitleSpacing;
        final height =
            math.max(
              math.max(iconSize.height, titlesHeight),
              buttonSize.aspectRatio,
            ) +
            _kPaddingS;

        final background = this.background;
        if (background != null) {
          background.layout(
            BoxConstraints.tightFor(width: maxWidth, height: height),
          );
          setOffset(background, .zero);
        }

        double dx = _kPadding;
        if (icon != null) {
          setOffset(icon, Offset(dx, (height - iconSize.height) / 2));
          dx += iconSize.width + spacing;
        }

        late var titleDy = (height - titlesHeight) / 2;
        if (title != null) {
          setOffset(title, Offset(dx, titleDy));
          titleDy += titleSize.height + subtitleSpacing;
        }

        if (subtitle != null) {
          setOffset(subtitle, Offset(dx, titleDy));
        }

        if (button != null) {
          setOffset(
            button,
            Offset(
              maxWidth - buttonSize.width - _kPadding,
              (height - buttonSize.height) / 2,
            ),
          );
        }

        size = constraints.constrainDimensions(maxWidth, height);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    final background = this.background;
    if (background != null) {
      BoxBorder.paintNonUniformBorder(
        context.canvas,
        offset & background.size,
        borderRadius: const .all(.circular(6)),
        textDirection: null,
        left: _kBorderSide,
        top: _kBorderSide,
        right: _kBorderSide,
        bottom: _kBorderSide,
        color: _backgroundColor,
      );
    }

    doPaint(background);
    doPaint(icon);
    doPaint(title);
    doPaint(subtitle);
    doPaint(button);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final button = this.button;
    if (button != null) {
      return onHitTest(button, result, position: position);
    }
    return false;
  }
}
