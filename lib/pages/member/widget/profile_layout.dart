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

const kHeaderHeight = 135.0;

const kAvatarSize = 80.0;
const _kAvatarLeftPadding = 20.0;
const _kAvatarTopPadding = 115.0;
const _kAvatarC = BoxConstraints.tightFor(
  width: kAvatarSize,
  height: kAvatarSize,
);

const _kPaddingBottom = 5.0;
const _kPrInfoSpacing = 3.0;

// vertical
const _kAvatarEffectiveHeight =
    kAvatarSize - (kHeaderHeight - _kAvatarTopPadding);
const _kAvatarOffsetV = Offset(_kAvatarLeftPadding, _kAvatarTopPadding);

const _kActionsTopPadding = 140.0;
const _kActionsLeftPadding = 160.0;
const _kActionsRightPadding = 15.0;
const _kActionsPaddingS = _kActionsLeftPadding + _kActionsRightPadding;

const _kNameSpacingV = 8.0;

// horizontal
const _kPaddingTopH = 45.0;
const _kPaddingH = 20.0;
const _kPaddingHHS = _kPaddingH * 2;
const _kPaddingHVS = _kPaddingTopH + _kPaddingBottom;

const _kUserInfoRatio = 0.625;

enum _ProfileType { avatar, actions, header, userInfo, prInfo }

class ProfileLayout
    extends SlottedMultiChildRenderObjectWidget<_ProfileType, RenderBox> {
  const ProfileLayout({
    super.key,
    required this.header,
    required this.avatar,
    required this.actions,
    required this.userInfo,
    required this.prInfo,
  });

  final Widget? header;
  final Widget avatar;
  final Widget actions;
  final Widget userInfo;
  final Widget? prInfo;

  @override
  Iterable<_ProfileType> get slots => _ProfileType.values;

  @override
  Widget? childForSlot(_ProfileType slot) => switch (slot) {
    .header => header,
    .avatar => avatar,
    .actions => actions,
    .userInfo => userInfo,
    .prInfo => prInfo,
  };

  @override
  RenderProfileLayout createRenderObject(BuildContext context) {
    return RenderProfileLayout();
  }
}

class RenderProfileLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_ProfileType, RenderBox> {
  RenderBox? get header => childForSlot(.header);
  RenderBox get avatar => childForSlot(.avatar)!;
  RenderBox get actions => childForSlot(.actions)!;
  RenderBox get userInfo => childForSlot(.userInfo)!;
  RenderBox? get prInfo => childForSlot(.prInfo);

  @override
  void performLayout() {
    final header = this.header;
    final avatar = this.avatar;
    final actions = this.actions;
    final userInfo = this.userInfo;
    final prInfo = this.prInfo;

    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final looseC = constraints.loosen();

    if (header != null) {
      double height = kHeaderHeight;

      header.layout(
        BoxConstraints.tightFor(width: maxWidth, height: kHeaderHeight),
      );
      setOffset(header, .zero);

      avatar.layout(_kAvatarC);
      setOffset(avatar, _kAvatarOffsetV);

      final actionsC = BoxConstraints.tightFor(
        width: maxWidth - _kActionsPaddingS,
      );
      final actionsSize =
          (actions..layout(actionsC, parentUsesSize: true)).size;
      setOffset(
        actions,
        Offset(
          maxWidth - actionsSize.width - _kActionsRightPadding,
          _kActionsTopPadding,
        ),
      );
      height += math.max(_kAvatarEffectiveHeight, actionsSize.height);

      height += _kNameSpacingV;
      final userInfoSize =
          (userInfo..layout(looseC, parentUsesSize: true)).size;
      setOffset(userInfo, Offset(0.0, height));
      height += userInfoSize.height;

      height += _kPaddingBottom;

      if (prInfo != null) {
        final prInfoSize = (prInfo..layout(looseC, parentUsesSize: true)).size;
        height += _kPrInfoSpacing;
        setOffset(prInfo, Offset(0.0, height));
        height += prInfoSize.height;
      }

      size = constraints.constrainDimensions(maxWidth, height);
    } else {
      avatar.layout(_kAvatarC);

      double dx = _kPaddingH;

      final remainWidth = maxWidth - _kPaddingHHS - kAvatarSize;

      final userInfoWidth = remainWidth * _kUserInfoRatio;
      final userInfoSize =
          (userInfo..layout(
                BoxConstraints.tightFor(width: userInfoWidth),
                parentUsesSize: true,
              ))
              .size;

      final actionsWidth = remainWidth - userInfoWidth;
      final actionsSize =
          (actions..layout(
                BoxConstraints.tightFor(width: actionsWidth),
                parentUsesSize: true,
              ))
              .size;

      Size prInfoSize = .zero;
      if (prInfo != null) {
        prInfoSize = (prInfo..layout(looseC, parentUsesSize: true)).size;
      }

      double height = math.max(
        kAvatarSize,
        math.max(userInfoSize.height, actionsSize.height),
      );

      setOffset(
        avatar,
        Offset(dx, (height - kAvatarSize) / 2 + _kPaddingTopH),
      );
      dx += kAvatarSize;

      setOffset(
        userInfo,
        Offset(dx, (height - userInfoSize.height) / 2 + _kPaddingTopH),
      );
      dx += userInfoWidth;

      setOffset(
        actions,
        Offset(dx, (height - actionsSize.height) / 2 + _kPaddingTopH),
      );

      height += _kPaddingHVS;

      if (prInfo != null) {
        height += _kPrInfoSpacing;
        setOffset(prInfo, Offset(0.0, height));
        height += prInfoSize.height;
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

    doPaint(header);
    doPaint(avatar);
    doPaint(actions);
    doPaint(userInfo);
    doPaint(prInfo);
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
