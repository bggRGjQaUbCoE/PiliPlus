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

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:flutter/foundation.dart' show ValueListenable, clampDouble;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, PipelineOwner, RenderObjectVisitor;
import 'package:flutter/widgets.dart';

const double kMinVideoSplitRatio = 0.30;
const double kMaxVideoSplitRatio = 0.85;
const double kMinVideoSplitLeftWidth = 240.0;
const double kMinVideoSplitRightWidth = 200.0;
const double kVideoSplitHandleSize = 44.0;

class VideoSplitLayoutResult {
  const VideoSplitLayoutResult({
    required this.playerWidth,
    required this.playerHeight,
    required this.rightWidth,
    required this.appBarHeight,
    required this.minRatio,
    required this.maxRatio,
  });

  final double playerWidth;
  final double playerHeight;
  final double rightWidth;
  final double appBarHeight;
  final double minRatio;
  final double maxRatio;
}

class VideoSplitMetricsHolder {
  double maxWidth = 0.0;
  double maxHeight = 0.0;
  EdgeInsets padding = EdgeInsets.zero;
  double appBarHeight = 0.0;
  double playerWidth = 0.0;
  double playerHeight = 0.0;
  double minRatio = kMinVideoSplitRatio;
  double maxRatio = kMaxVideoSplitRatio;

  void update({
    required double maxWidth,
    required double maxHeight,
    required EdgeInsets padding,
    required VideoSplitLayoutResult result,
  }) {
    this.maxWidth = maxWidth;
    this.maxHeight = maxHeight;
    this.padding = padding;
    appBarHeight = result.appBarHeight;
    playerWidth = result.playerWidth;
    playerHeight = result.playerHeight;
    minRatio = result.minRatio;
    maxRatio = result.maxRatio;
  }
}

VideoSplitLayoutResult computeVideoSplitLayout({
  required double maxWidth,
  required double maxHeight,
  required EdgeInsets padding,
  required double appBarHeight,
  required bool isFullScreen,
  double? splitRatio,
}) {
  if (isFullScreen) {
    return VideoSplitLayoutResult(
      playerWidth: maxWidth,
      playerHeight: maxHeight,
      rightWidth: 0.0,
      appBarHeight: appBarHeight,
      minRatio: kMinVideoSplitRatio,
      maxRatio: kMaxVideoSplitRatio,
    );
  }

  final maxAvailableHeight = math.max(0.0, maxHeight - appBarHeight);
  final maxWidthForHeight =
      maxAvailableHeight * Style.aspectRatio16x9 + padding.left;
  final double minRatio = maxWidth > 0
      ? clampDouble(
          math.max(maxWidth * kMinVideoSplitRatio, kMinVideoSplitLeftWidth) /
              maxWidth,
          kMinVideoSplitRatio,
          kMaxVideoSplitRatio,
        )
      : kMinVideoSplitRatio;
  final double maxWidthLimit = math.min(
    maxWidth * kMaxVideoSplitRatio,
    math.min(
      maxWidth - kMinVideoSplitRightWidth,
      maxWidthForHeight,
    ),
  );
  final double maxRatio = maxWidth > 0
      ? clampDouble(
          maxWidthLimit / maxWidth,
          minRatio,
          kMaxVideoSplitRatio,
        )
      : kMaxVideoSplitRatio;

  double playerWidth;
  double rightWidth;
  if (splitRatio == null) {
    playerWidth = maxWidth > 0
        ? clampDouble(maxHeight / maxWidth * 1.08, 0.5, 0.7) * maxWidth
        : 0.0;
    rightWidth = maxWidth - playerWidth;
    if (maxWidth >= 720) {
      rightWidth = clampDouble(rightWidth, 360, 425);
      playerWidth = maxWidth - rightWidth;
    }
  } else {
    final effectiveRatio = clampDouble(
      splitRatio,
      minRatio,
      maxRatio,
    );
    playerWidth = maxWidth * effectiveRatio;
    rightWidth = math.max(0.0, maxWidth - playerWidth);
  }

  final playerHeight = math.min(
    maxAvailableHeight,
    math.max(0.0, playerWidth - padding.left) / Style.aspectRatio16x9,
  );

  return VideoSplitLayoutResult(
    playerWidth: playerWidth,
    playerHeight: playerHeight,
    rightWidth: rightWidth,
    appBarHeight: appBarHeight,
    minRatio: minRatio,
    maxRatio: maxRatio,
  );
}

enum _VideoType { appBar, player, body, intro, handle, overlay }

class VideoLayout
    extends SlottedMultiChildRenderObjectWidget<_VideoType, RenderBox> {
  const VideoLayout({
    super.key,
    required this.layoutType,

    required this.appBar,
    required this.player,
    required this.body,
    required this.intro,
    this.handle,
    this.overlay,
    this.splitRatio,
    this.splitRatioListenable,
    this.metricsHolder,

    required this.padding,
    required this.isPortrait,
    required this.isFullScreen,
  });

  final VideoLayoutType layoutType;

  final Widget? appBar;
  final Widget player;
  final Widget body;
  final Widget? intro;
  final Widget? handle;
  final Widget? overlay;
  final double? splitRatio;
  final ValueListenable<double?>? splitRatioListenable;
  final VideoSplitMetricsHolder? metricsHolder;

  final EdgeInsets padding;
  final bool isPortrait;
  final bool isFullScreen;

  @override
  Iterable<_VideoType> get slots => _VideoType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .appBar => appBar,
    .player => player,
    .body => body,
    .intro => intro,
    .handle => handle,
    .overlay => overlay,
  };

  @override
  _RenderVideoLayout createRenderObject(BuildContext context) {
    return _RenderVideoLayout(
      layoutType: layoutType,
      padding: padding,
      isPortrait: isPortrait,
      isFullScreen: isFullScreen,
      splitRatio: splitRatio,
      splitRatioListenable: splitRatioListenable,
      metricsHolder: metricsHolder,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVideoLayout renderObject,
  ) {
    renderObject
      ..layoutType = layoutType
      ..padding = padding
      ..isPortrait = isPortrait
      ..isFullScreen = isFullScreen
      ..splitRatio = splitRatio
      ..splitRatioListenable = splitRatioListenable
      ..metricsHolder = metricsHolder;
  }
}

class _RenderVideoLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_VideoType, RenderBox> {
  RenderBox? get appBar => childForSlot(.appBar);
  RenderBox get player => childForSlot(.player)!;
  RenderBox get body => childForSlot(.body)!;
  RenderBox? get intro => childForSlot(.intro);
  RenderBox? get handle => childForSlot(.handle);
  RenderBox? get overlay => childForSlot(.overlay);

  _RenderVideoLayout({
    required this._layoutType,
    required this._padding,
    required this._isPortrait,
    required this._isFullScreen,
    this._splitRatio,
    this._splitRatioListenable,
    this._metricsHolder,
  });

  VideoLayoutType _layoutType;
  set layoutType(VideoLayoutType value) {
    if (_layoutType == value) return;
    _layoutType = value;
    markNeedsLayout();
  }

  EdgeInsets _padding;
  EdgeInsets get padding => _padding;
  set padding(EdgeInsets value) {
    if (_padding == value) return;
    _padding = value;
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

  double? _splitRatio;
  set splitRatio(double? value) {
    if (_splitRatio == value) return;
    _splitRatio = value;
    markNeedsLayout();
  }

  ValueListenable<double?>? _splitRatioListenable;
  set splitRatioListenable(ValueListenable<double?>? value) {
    if (identical(_splitRatioListenable, value)) return;
    if (attached) {
      _splitRatioListenable?.removeListener(markNeedsLayout);
    }
    _splitRatioListenable = value;
    if (attached) {
      _splitRatioListenable?.addListener(markNeedsLayout);
    }
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _splitRatioListenable?.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _splitRatioListenable?.removeListener(markNeedsLayout);
    super.detach();
  }

  VideoSplitMetricsHolder? _metricsHolder;
  set metricsHolder(VideoSplitMetricsHolder? value) {
    if (identical(_metricsHolder, value)) return;
    _metricsHolder = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;

    Size appBarSize = .zero;
    final appBar = this.appBar;
    if (appBar != null) {
      appBarSize = Size(maxWidth, isFullScreen ? 0.0 : padding.top);
      appBar.layout(BoxConstraints.tight(appBarSize));
      setOffset(appBar, .zero);
    }

    switch (_layoutType) {
      case .V:
        throw ArgumentError();

      case .HLV:
        double playerWidth, playerHeight, bodyWidth;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          bodyWidth = 0.0;
        } else {
          playerHeight = maxHeight - appBarSize.height - padding.bottom;
          playerWidth = playerHeight / Style.aspectRatio16x9;
          bodyWidth = math.max(
            0.0,
            (maxWidth - playerWidth - padding.horizontal) / 2,
          );
        }
        final player = this.player;
        final playerSize = Size(playerWidth, playerHeight);
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(
          player,
          Offset(
            isFullScreen ? 0.0 : (maxWidth - playerWidth) / 2,
            appBarSize.height,
          ),
        );

        if (!isFullScreen) {
          final intro = this.intro;
          final dy = appBarSize.height;
          final bodyHeight = maxHeight - dy;
          if (intro != null) {
            final introSize = Size(bodyWidth - padding.left, bodyHeight);
            intro.layout(BoxConstraints.tight(introSize));
            setOffset(intro, Offset(padding.left, dy));
          }

          final body = this.body;
          final bodySize = Size(bodyWidth - padding.right, bodyHeight);
          body.layout(BoxConstraints.tight(bodySize));
          setOffset(body, Offset(maxWidth - bodyWidth - padding.right, dy));
        }

      case .HLH:
        final effectiveSplitRatio = _splitRatioListenable != null
            ? _splitRatioListenable!.value
            : _splitRatio;
        final layout = computeVideoSplitLayout(
          maxWidth: maxWidth,
          maxHeight: maxHeight,
          padding: padding,
          appBarHeight: appBarSize.height,
          isFullScreen: isFullScreen,
          splitRatio: effectiveSplitRatio,
        );
        _metricsHolder?.update(
          maxWidth: maxWidth,
          maxHeight: maxHeight,
          padding: padding,
          result: layout,
        );

        final playerWidth = layout.playerWidth;
        final playerHeight = layout.playerHeight;
        final rightWidth = layout.rightWidth;

        final player = this.player;
        final playerSize = Size(
          isFullScreen
              ? playerWidth
              : math.max(0.0, playerWidth - padding.left),
          playerHeight,
        );
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(
          player,
          Offset(isFullScreen ? 0.0 : padding.left, appBarSize.height),
        );

        if (!isFullScreen) {
          final intro = this.intro;
          if (intro != null) {
            final dy = appBarSize.height + playerHeight;
            final introSize = Size(
              math.max(0.0, playerWidth - padding.left),
              math.max(0.0, maxHeight - dy),
            );
            intro.layout(BoxConstraints.tight(introSize));
            setOffset(intro, Offset(padding.left, dy));
          }

          final body = this.body;
          final bodySize = Size(
            math.max(0.0, rightWidth - padding.right),
            math.max(0.0, maxHeight - appBarSize.height),
          );
          body.layout(BoxConstraints.tight(bodySize));
          setOffset(body, Offset(playerWidth, appBarSize.height));

          final handle = this.handle;
          if (handle != null) {
            handle.layout(
              const BoxConstraints.tightFor(
                width: kVideoSplitHandleSize,
                height: kVideoSplitHandleSize,
              ),
            );
            final handleX = clampDouble(
              playerWidth - kVideoSplitHandleSize / 2,
              0.0,
              math.max(0.0, maxWidth - kVideoSplitHandleSize),
            );
            final handleY = clampDouble(
              appBarSize.height +
                  (maxHeight - appBarSize.height) / 2 -
                  kVideoSplitHandleSize / 2,
              0.0,
              math.max(0.0, maxHeight - kVideoSplitHandleSize),
            );
            setOffset(handle, Offset(handleX, handleY));
          }

          final overlay = this.overlay;
          if (overlay != null) {
            overlay.layout(BoxConstraints.tight(size));
            setOffset(overlay, .zero);
          }
        }

      case .HS:
        double playerWidth, playerHeight, bottomHeight;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          bottomHeight = 0.0;
        } else {
          playerWidth = maxWidth;
          playerHeight = maxHeight / 2.5;
          bottomHeight = math.max(
            0.0,
            maxHeight - playerHeight - appBarSize.height,
          );
        }

        final player = this.player;
        final playerSize = Size(playerWidth, playerHeight);
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(player, Offset(0.0, appBarSize.height));

        if (!isFullScreen) {
          final bodyWith = maxWidth - padding.horizontal;
          final dy = appBarSize.height + playerHeight;
          final bodySize = Size(bodyWith, bottomHeight);
          final body = this.body..layout(BoxConstraints.tight(bodySize));
          setOffset(
            body,
            Offset(maxWidth - bodyWith - padding.right, dy),
          );
        }

      case .SH || .SV:
        double playerWidth, playerHeight, rightWidth;
        if (isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          rightWidth = 0.0;
        } else {
          playerHeight = maxHeight - padding.bottom;
          playerWidth =
              padding.left +
              (_layoutType == .SH
                  ? playerHeight * Style.aspectRatio16x9
                  : playerHeight / Style.aspectRatio16x9);
          rightWidth = maxWidth - playerWidth;
        }
        final player = this.player;
        final playerSize = Size(
          isFullScreen ? playerWidth : playerWidth - padding.left,
          playerHeight,
        );
        player.layout(BoxConstraints.tight(playerSize));
        setOffset(
          player,
          Offset(isFullScreen ? 0.0 : padding.left, appBarSize.height),
        );

        if (!isFullScreen) {
          final body = this.body;
          final bodySize = Size(
            rightWidth - padding.right,
            maxHeight - appBarSize.height,
          );
          body.layout(BoxConstraints.tight(bodySize));
          setOffset(body, Offset(playerWidth, appBarSize.height));
        }
    }

    if (!isFullScreen && _layoutType != .HLH) {
      final handle = this.handle;
      if (handle != null) {
        handle.layout(const BoxConstraints.tightFor(width: 0, height: 0));
        setOffset(handle, .zero);
      }
      final overlay = this.overlay;
      if (overlay != null) {
        overlay.layout(const BoxConstraints.tightFor(width: 0, height: 0));
        setOffset(overlay, .zero);
      }
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox? child) {
      if (child != null) {
        context.paintChild(child, getOffset(child) + offset);
      }
    }

    doPaint(player);
    doPaint(appBar);
    if (!_isFullScreen) {
      doPaint(body);
      doPaint(intro);
      if (_layoutType == .HLH) {
        doPaint(handle);
        doPaint(overlay);
      }
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_isFullScreen) {
      return onHitTest(player, result, position: position);
    }
    final handle = this.handle;
    if (_layoutType == .HLH &&
        handle != null &&
        onHitTest(handle, result, position: position)) {
      return true;
    }
    final overlay = this.overlay;
    for (final child in children) {
      if (identical(child, handle) || identical(child, overlay)) {
        continue;
      }
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    return false;
  }

  @override
  void visitChildren(RenderObjectVisitor visitor) {
    if (_isFullScreen) {
      visitor(player);
      final appBar = this.appBar;
      if (appBar != null) visitor(appBar);
    } else {
      children.forEach(visitor);
    }
  }
}
