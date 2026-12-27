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
import 'package:PiliPlus/pages/video/reply/widgets/reply_header_layout.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

enum _ReplyType {
  header,
  vote,
  message,
  pictures,
  actions,
  replies,
  divider,
}

// const _kPadWidth = 360.0;

const _kLeftPadding = 12.0;
const _kTopPadding = 14.0;
const _kRightPadding = 8.0;
const _kBottomPadding = 5.0;
const _kPaddingH = _kLeftPadding + _kRightPadding;

const _kHeaderBottomSpacing = 10.0;
const _kHeaderTotalHeight = kReplyAvatarSize + _kHeaderBottomSpacing;

const _kContentLeftPadding = 45.0;
const _kContentRightPadding = 6.0;
const _kContentDx = _kLeftPadding + _kContentLeftPadding;
const _kContentPaddingH = _kContentLeftPadding + _kContentRightPadding;

const _kPicBottomSpacing = 4.0;

const _kActionHeight = 32.0;
const _kActionLeftPadding = 38.0;
const _kActionRightPadding = 1.0;
const _kActionTopSpacing = 4.0;
const _kActionDx = _kLeftPadding + _kActionLeftPadding;
const _kActionPaddingH = _kActionLeftPadding + _kActionRightPadding;

const _kRepliesTopSpacing = 5.0;
const _kRepliesBottomSpacing = 12.0;

const _kDividerHeight = 0.3;

class ReplyLayout
    extends SlottedMultiChildRenderObjectWidget<_ReplyType, RenderBox> {
  const ReplyLayout({
    super.key,
    this.pad = true,
    required this.header,
    required this.vote,
    required this.message,
    required this.pictures,
    required this.actions,
    required this.replies,
    required this.divider,
  });

  final bool pad;

  final Widget header;
  final Widget? vote;
  final Widget message;
  final Widget? pictures;
  final Widget? actions;
  final Widget? replies;
  final Widget? divider;

  @override
  Iterable<_ReplyType> get slots => _ReplyType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .header => header,
    .vote => vote,
    .message => message,
    .pictures => pictures,
    .actions => actions,
    .replies => replies,
    .divider => divider,
  };

  @override
  _RenderReplyLayout createRenderObject(BuildContext context) {
    return _RenderReplyLayout(pad: pad);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderReplyLayout renderObject,
  ) {
    renderObject.pad = pad;
  }
}

class _RenderReplyLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_ReplyType, RenderBox> {
  RenderBox get header => childForSlot(.header)!;
  RenderBox? get vote => childForSlot(.vote);
  RenderBox get message => childForSlot(.message)!;
  RenderBox? get pictures => childForSlot(.pictures);
  RenderBox? get actions => childForSlot(.actions);
  RenderBox? get replies => childForSlot(.replies);
  RenderBox? get divider => childForSlot(.divider);

  _RenderReplyLayout({
    required this._pad,
  });

  bool _pad;
  bool get needsPad => _pad;
  set pad(bool value) {
    if (_pad == value) return;
    _pad = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;

    double dy = _kTopPadding;

    final childWidth = maxWidth - _kPaddingH;

    final header = this.header
      ..layout(
        BoxConstraints.tightFor(width: childWidth, height: kReplyAvatarSize),
      );
    setOffset(header, const Offset(_kLeftPadding, _kTopPadding));
    dy += _kHeaderTotalHeight;

    // final needsPad = pad && maxWidth > _kPadWidth;
    final double contentWidth, contentDx;
    if (needsPad) {
      contentWidth = childWidth - _kContentPaddingH;
      contentDx = _kContentDx;
    } else {
      contentWidth = childWidth - _kContentRightPadding;
      contentDx = _kLeftPadding;
    }
    final contentC = BoxConstraints(maxWidth: contentWidth);

    final vote = this.vote;
    if (vote != null) {
      final voteSize = (vote..layout(contentC, parentUsesSize: true)).size;
      setOffset(vote, Offset(contentDx, dy));
      dy += voteSize.height;
    }

    final message = this.message;
    final messageSize = (message..layout(contentC, parentUsesSize: true)).size;
    setOffset(message, Offset(contentDx, dy));
    dy += messageSize.height;

    final pictures = this.pictures;
    if (pictures != null) {
      final picturesSize =
          (pictures..layout(contentC, parentUsesSize: true)).size;
      setOffset(pictures, Offset(contentDx, dy));
      dy += picturesSize.height + _kPicBottomSpacing;
    }

    final actions = this.actions;
    if (actions != null) {
      final double actionDx;
      final Size actionsSize;
      if (needsPad) {
        actionsSize = Size(childWidth - _kActionPaddingH, _kActionHeight);
        actionDx = _kActionDx;
      } else {
        actionsSize = Size(maxWidth - 12.0, _kActionHeight);
        actionDx = 4.0;
      }

      actions.layout(BoxConstraints.tight(actionsSize));
      dy += _kActionTopSpacing;
      setOffset(actions, Offset(actionDx, dy));
      dy += actionsSize.height;
    }

    final replies = this.replies;
    if (replies != null) {
      final repliesSize =
          (replies..layout(contentC, parentUsesSize: true)).size;
      dy += _kRepliesTopSpacing;
      setOffset(replies, Offset(contentDx, dy));
      dy += repliesSize.height + _kRepliesBottomSpacing;
    } else {
      dy += _kBottomPadding;
    }

    final divider = this.divider;
    if (divider != null) {
      divider.layout(
        BoxConstraints.tightFor(width: contentWidth, height: _kDividerHeight),
      );
      setOffset(divider, Offset(contentDx, dy));
      dy += _kDividerHeight;
    }

    size = constraints.constrainDimensions(maxWidth, dy);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(header);
    doPaint(vote);
    doPaint(message);
    doPaint(pictures);
    doPaint(actions);
    doPaint(replies);
    doPaint(divider);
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
