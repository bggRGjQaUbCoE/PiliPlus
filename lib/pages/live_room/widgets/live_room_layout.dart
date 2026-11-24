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

// ignore_for_file: no_leading_underscores_for_local_identifiers, library_private_types_in_public_api

import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderObjectVisitor;
import 'package:material_ui/material_ui.dart';

enum _LiveRoomType {
  chat,
  appBar,
  player,
  input,
  background,
}

// ignore: constant_identifier_names
enum _LayoutType { PP, PH, H }

const _kInputHeight = 70.0;
const _kMaxChatWidth = 400.0;
const _kChatPadding = 12.0;

class LiveRoomLayout
    extends SlottedMultiChildRenderObjectWidget<_LiveRoomType, RenderBox> {
  const LiveRoomLayout({
    super.key,
    required this.chat,
    required this.appBar,
    required this.player,
    required this.input,
    required this.background,

    required this.padding,
    required this.isVertical,
    required this.isPortrait,
    required this.isFullScreen,
  });

  final Widget chat;
  final Widget appBar;
  final Widget player;
  final Widget input;
  final Widget background;

  final EdgeInsets padding;
  final bool isVertical;
  final bool isPortrait;
  final bool isFullScreen;

  @override
  Iterable<_LiveRoomType> get slots => _LiveRoomType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .chat => chat,
    .appBar => appBar,
    .player => player,
    .input => input,
    .background => background,
  };

  @override
  _RenderLiveRoomLayout createRenderObject(BuildContext context) {
    return _RenderLiveRoomLayout(
      padding: padding,
      isVertical: isVertical,
      isPortrait: isPortrait,
      isFullScreen: isFullScreen,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLiveRoomLayout renderObject,
  ) {
    renderObject
      ..padding = padding
      ..isVertical = isVertical
      ..isPortrait = isPortrait
      ..isFullScreen = isFullScreen;
  }
}

class _RenderLiveRoomLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_LiveRoomType, RenderBox> {
  RenderBox get chat => childForSlot(.chat)!;
  RenderBox get appBar => childForSlot(.appBar)!;
  RenderBox get player => childForSlot(.player)!;
  RenderBox get input => childForSlot(.input)!;
  RenderBox get background => childForSlot(.background)!;

  _RenderLiveRoomLayout({
    required this._padding,
    required this._isVertical,
    required this._isPortrait,
    required this._isFullScreen,
  });

  EdgeInsets _padding;
  EdgeInsets get padding => _padding;
  set padding(EdgeInsets value) {
    if (_padding == value) return;
    _padding = value;
    markNeedsLayout();
  }

  bool _isVertical;
  bool get isVertical => _isVertical;
  set isVertical(bool value) {
    if (_isVertical == value) return;
    _isVertical = value;
    markNeedsLayout();
  }

  bool _isPortrait;
  bool get isPortrait => _isPortrait;
  set isPortrait(bool value) {
    if (_isPortrait == value) return;
    _isPortrait = value;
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
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;

    final __isPortrait = size.isPortrait;

    final background = this.background..layout(constraints);
    setOffset(background, .zero);

    final Size appBarSize;
    final Size playerSize;
    Size inputSize = .zero;

    final appBar = this.appBar;
    appBarSize = Size(
      maxWidth,
      isFullScreen
          ? __isPortrait
                ? padding.top
                : 0.0
          : padding.top + kToolbarHeight,
    );
    appBar.layout(BoxConstraints.tight(appBarSize));
    setOffset(appBar, .zero);

    final _LayoutType layoutType = __isPortrait
        ? isVertical
              ? .PP
              : .PH
        : .H;

    switch (layoutType) {
      case .PP:
        if (!isFullScreen) {
          final input = this.input;
          inputSize = Size(maxWidth, _kInputHeight + padding.bottom);
          input.layout(BoxConstraints.tight(inputSize));
          setOffset(input, Offset(0.0, maxHeight - inputSize.height));
        }

        final player = this.player;
        final playerHeight = maxHeight - appBarSize.height - inputSize.height;
        playerSize = Size(maxWidth, playerHeight);
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(player, Offset(0.0, appBarSize.height));

        if (!isFullScreen) {
          final chatHeight = maxHeight * 0.32;
          final chat = this.chat
            ..layout(
              BoxConstraints.tightFor(width: maxWidth, height: chatHeight),
            );
          setOffset(
            chat,
            Offset(0.0, maxHeight - inputSize.height - 55 - chatHeight),
          );
        }

      case .PH:
        final player = this.player;
        final playerHeight = isFullScreen
            ? maxHeight - appBarSize.height
            : maxWidth / Style.aspectRatio16x9;
        playerSize = Size(maxWidth, playerHeight);
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(player, Offset(0.0, appBarSize.height));

        if (!isFullScreen) {
          final input = this.input;
          inputSize = Size(maxWidth, _kInputHeight + padding.bottom);
          input.layout(BoxConstraints.tight(inputSize));
          setOffset(input, Offset(0.0, maxHeight - inputSize.height));
        }

        if (!isFullScreen) {
          final chatOffsetY = appBarSize.height + playerHeight + _kChatPadding;
          final chat = this.chat
            ..layout(
              BoxConstraints.tightFor(
                width: maxWidth,
                height:
                    maxHeight - chatOffsetY - inputSize.height - _kChatPadding,
              ),
            );
          setOffset(chat, Offset(0.0, chatOffsetY));
        }

      case .H:
        final player = this.player;
        double playerWidth, playerHeight, rightWidth;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          rightWidth = 0.0;
        } else {
          playerWidth =
              clampDouble(maxHeight / maxWidth * 1.08, 0.56, 0.7) * maxWidth;
          rightWidth = math.min(_kMaxChatWidth, maxWidth - playerWidth);
          playerWidth = maxWidth - rightWidth;
          rightWidth -= padding.right;
          playerHeight = isFullScreen
              ? maxHeight
              : maxHeight - appBarSize.height - padding.bottom;
        }
        playerSize = Size(
          isFullScreen ? playerWidth : playerWidth - padding.left,
          playerHeight,
        );
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(
          player,
          Offset(isFullScreen ? 0.0 : padding.left, appBarSize.height),
        );

        if (!isFullScreen) {
          final input = this.input;
          inputSize = Size(rightWidth, _kInputHeight + padding.bottom);
          input.layout(BoxConstraints.tight(inputSize));
          setOffset(input, Offset(playerWidth, maxHeight - inputSize.height));
        }

        if (!isFullScreen) {
          final chatOffsetY = appBarSize.height;
          final chat = this.chat
            ..layout(
              BoxConstraints.tightFor(
                width: rightWidth,
                height:
                    maxHeight - chatOffsetY - inputSize.height - _kChatPadding,
              ),
            );
          setOffset(chat, Offset(playerWidth, chatOffsetY));
        }
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.drawRect(offset & size, Paint()..color = Colors.black);

    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    if (!isFullScreen) {
      doPaint(background);
      doPaint(input);
    }
    doPaint(player);
    doPaint(appBar);
    if (!isFullScreen) {
      doPaint(chat);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (isFullScreen) {
      if (onHitTest(player, result, position: position)) {
        return true;
      }
    } else {
      for (final type in _LiveRoomType.values) {
        final child = childForSlot(type);
        if (child == null) continue;
        final isHit = onHitTest(child, result, position: position);
        if (isHit) return true;
      }
    }
    return false;
  }

  @override
  void visitChildren(RenderObjectVisitor visitor) {
    if (isFullScreen) {
      visitor(player);
      visitor(appBar);
      visitor(chat);
    } else {
      children.forEach(visitor);
    }
  }
}
