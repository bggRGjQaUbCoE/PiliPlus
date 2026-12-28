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
import 'package:flutter/gestures.dart'
    show HitTestEntry, HitTestTarget, TapGestureRecognizer;
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

enum _AuthorLayoutType { avatar, uname, subtitle, fanNum, decorate, action }

const kDynAvatarSize = 40.0;
const _kDynAvatarC = BoxConstraints.tightFor(
  width: kDynAvatarSize,
  height: kDynAvatarSize,
);
const _kDynAvatarSpacing = 10.0;
const _kDynUnameDx = kDynAvatarSize + _kDynAvatarSpacing;
const kDynDecorateHeight = 32.0;
const _kDynDecorateWidth = 84.0;
const _kDynDecorateC = BoxConstraints(maxHeight: kDynDecorateHeight);
const kDynActionSize = 32.0;
const _kDynActionDy = (kDynAvatarSize - kDynActionSize) / 2;

class AuthorLayout
    extends SlottedMultiChildRenderObjectWidget<_AuthorLayoutType, RenderBox> {
  const AuthorLayout({
    super.key,
    required this.avatar,
    required this.uname,
    required this.subtitle,
    required this.fanNum,
    required this.decorate,
    required this.action,
    required this.toUserPage,
  });

  final Widget avatar;
  final Widget uname;
  final Widget? subtitle;
  final Widget? fanNum;
  final Widget? decorate;
  final Widget? action;
  final GestureTapCallback? toUserPage;

  @override
  Iterable<_AuthorLayoutType> get slots => _AuthorLayoutType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .avatar => avatar,
    .uname => uname,
    .subtitle => subtitle,
    .fanNum => fanNum,
    .decorate => decorate,
    .action => action,
  };

  @override
  _RenderAuthorLayout createRenderObject(BuildContext context) {
    return _RenderAuthorLayout(toUserPage: toUserPage);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAuthorLayout renderObject,
  ) {
    renderObject.toUserPage = toUserPage;
  }
}

class _RenderAuthorLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_AuthorLayoutType, RenderBox> {
  RenderBox get avatar => childForSlot(.avatar)!;
  RenderBox get uname => childForSlot(.uname)!;
  RenderBox? get subtitle => childForSlot(.subtitle);
  RenderBox? get fanNum => childForSlot(.fanNum);
  RenderBox? get decorate => childForSlot(.decorate);
  RenderBox? get action => childForSlot(.action);

  _RenderAuthorLayout({
    required GestureTapCallback? toUserPage,
  }) {
    if (toUserPage != null) {
      tapGestureRecognizer.onTap = toUserPage;
    }
  }

  double _userInfoWidth = 0.0;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final looseC = constraints.loosen();
    final maxWidth = constraints.maxWidth;
    var remainWidth = maxWidth;

    final avatar = this.avatar..layout(_kDynAvatarC);
    setOffset(avatar, .zero);

    final action = this.action;
    Size actionSize = .zero;
    if (action != null) {
      actionSize = const Size.square(kDynActionSize);
      action.layout(BoxConstraints.tight(actionSize));
      setOffset(action, Offset(maxWidth - kDynActionSize, _kDynActionDy));
      remainWidth -= kDynActionSize;
    }

    final decorate = this.decorate;
    Size decorateSize = .zero;
    if (decorate != null) {
      decorateSize =
          (decorate..layout(_kDynDecorateC, parentUsesSize: true)).size;
      final decorateDx = remainWidth - decorateSize.width;
      setOffset(
        decorate,
        Offset(decorateDx, (kDynAvatarSize - decorateSize.height) / 2),
      );

      final fanNum = this.fanNum;
      if (fanNum != null) {
        final fanNumSize = (fanNum..layout(looseC, parentUsesSize: true)).size;
        setOffset(
          fanNum,
          Offset(
            remainWidth - kDynDecorateHeight - fanNumSize.width,
            (kDynAvatarSize - fanNumSize.height) / 2,
          ),
        );
      }

      remainWidth -= math.min(_kDynDecorateWidth, decorateSize.width);
    }

    final uname = this.uname;
    final unameC = BoxConstraints(maxWidth: remainWidth - _kDynUnameDx);

    final subtitle = this.subtitle;
    Size subtitleSize = .zero;
    if (subtitle != null) {
      subtitleSize = (subtitle..layout(unameC, parentUsesSize: true)).size;
    }

    final unameSize = (uname..layout(unameC, parentUsesSize: true)).size;
    final unameTotalHeight = unameSize.height + subtitleSize.height;
    final unameDy = (kDynAvatarSize - unameTotalHeight) / 2;
    setOffset(uname, Offset(_kDynUnameDx, unameDy));

    if (subtitle != null) {
      setOffset(subtitle, Offset(_kDynUnameDx, unameDy + unameSize.height));
    }
    _userInfoWidth =
        _kDynUnameDx + math.max(unameSize.width, subtitleSize.width);

    size = constraints.constrainDimensions(maxWidth, kDynAvatarSize);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(avatar);
    doPaint(uname);
    doPaint(subtitle);
    doPaint(fanNum);
    doPaint(decorate);
    doPaint(action);
  }

  set toUserPage(GestureTapCallback? value) {
    if (value == null) {
      _disposeGestureRecognizer();
    } else {
      tapGestureRecognizer.onTap = value;
    }
  }

  TapGestureRecognizer? _tapGestureRecognizer;
  TapGestureRecognizer get tapGestureRecognizer =>
      _tapGestureRecognizer ??= TapGestureRecognizer();

  void _disposeGestureRecognizer() {
    if (_tapGestureRecognizer == null) return;
    _tapGestureRecognizer!
      ..onTap = null
      ..dispose();
    _tapGestureRecognizer = null;
  }

  @override
  void dispose() {
    _disposeGestureRecognizer();
    super.dispose();
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry<HitTestTarget> entry) {
    if (event is PointerDownEvent) {
      _tapGestureRecognizer?.addPointer(event);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_tapGestureRecognizer != null && position.dx < _userInfoWidth) {
      return true;
    }
    final action = this.action;
    if (action != null) {
      return onHitTest(action, result, position: position);
    }
    return false;
  }
}
