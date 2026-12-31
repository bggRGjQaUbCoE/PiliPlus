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

import 'dart:math' as math;

import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:flutter/foundation.dart' show ValueListenable, clampDouble;
import 'package:flutter/gestures.dart'
    show
        DeviceGestureSettings,
        DoubleTapGestureRecognizer,
        DragStartBehavior,
        PanGestureRecognizer;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

const double _kHandlePillWidth = 8.0;
const double _kHandlePillHeight = 28.0;
const double _kHandleGripWidth = 2.0;
const double _kHandleGripHeight = 12.0;
const double _kHandleTouchSlop = 4.0;

class VideoSplitHandle extends StatefulWidget {
  const VideoSplitHandle({
    super.key,
    required this.controlsVisible,
    required this.metricsHolder,
    required this.splitRatio,
    required this.isDraggingNotifier,
    required this.onCommitRatio,
    required this.onResetRatio,
    this.hideOnControls = true,
    this.enableHaptic = true,
  });

  final bool controlsVisible;
  final VideoSplitMetricsHolder metricsHolder;
  final ValueNotifier<double?> splitRatio;
  final ValueNotifier<bool> isDraggingNotifier;
  final ValueChanged<double> onCommitRatio;
  final VoidCallback onResetRatio;
  final bool hideOnControls;
  final bool enableHaptic;

  @override
  State<VideoSplitHandle> createState() => _VideoSplitHandleState();
}

class _VideoSplitHandleState extends State<VideoSplitHandle> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isDragging = false;
  double _dragStartGlobalX = 0.0;
  double _dragStartPlayerWidth = 0.0;
  bool _hitBoundary = false;

  void _onPanDown(DragDownDetails details) {
    setState(() {
      _isPressed = true;
    });
  }

  void _onPanStart(DragStartDetails details) {
    final metrics = widget.metricsHolder;
    if (metrics.maxWidth <= 0) return;

    setState(() {
      _isDragging = true;
      _isPressed = true;
    });
    _dragStartGlobalX = details.globalPosition.dx;
    _dragStartPlayerWidth = metrics.playerWidth;
    _hitBoundary = false;
    widget.isDraggingNotifier.value = true;
    widget.splitRatio.value = clampDouble(
      metrics.playerWidth / metrics.maxWidth,
      metrics.minRatio,
      metrics.maxRatio,
    );
    if (widget.enableHaptic) {
      HapticFeedback.selectionClick();
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;
    final metrics = widget.metricsHolder;
    if (metrics.maxWidth <= 0) return;

    final dx = details.globalPosition.dx - _dragStartGlobalX;
    final rawRatio = (_dragStartPlayerWidth + dx) / metrics.maxWidth;
    final clamped = clampDouble(rawRatio, metrics.minRatio, metrics.maxRatio);

    final atBoundary =
        rawRatio <= metrics.minRatio || rawRatio >= metrics.maxRatio;
    if (atBoundary && !_hitBoundary) {
      _hitBoundary = true;
      if (widget.enableHaptic) {
        HapticFeedback.lightImpact();
      }
    } else if (!atBoundary && _hitBoundary) {
      _hitBoundary = false;
    }

    widget.splitRatio.value = clamped;
  }

  void _onPanEnd(DragEndDetails details) {
    final committed = widget.splitRatio.value;
    widget.isDraggingNotifier.value = false;
    setState(() {
      _isDragging = false;
      _isPressed = false;
    });
    _hitBoundary = false;
    if (committed != null) {
      widget.onCommitRatio(committed);
    }
  }

  void _onPanCancel() {
    if (_isDragging) {
      widget.isDraggingNotifier.value = false;
    }
    if (mounted) {
      setState(() {
        _isDragging = false;
        _isPressed = false;
      });
    }
    _hitBoundary = false;
  }

  void _onDoubleTap() {
    widget.isDraggingNotifier.value = false;
    widget.splitRatio.value = null;
    setState(() {
      _isDragging = false;
      _isPressed = false;
    });
    _hitBoundary = false;
    if (widget.enableHaptic) {
      HapticFeedback.mediumImpact();
    }
    widget.onResetRatio();
  }

  @override
  void didUpdateWidget(covariant VideoSplitHandle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hideOnControls &&
        widget.controlsVisible &&
        !_isDragging &&
        _isPressed) {
      _isPressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final isHidden =
        widget.hideOnControls && widget.controlsVisible && !_isDragging;
    final active = _isPressed || _isDragging;
    final hovered = _isHovered && !active;

    final pill = AnimatedScale(
      scale: active
          ? 1.18
          : hovered
          ? 1.08
          : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: _kHandlePillWidth,
        height: _kHandlePillHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(Radius.circular(4.0)),
          color: active
              ? colorScheme.primary.withValues(alpha: 0.95)
              : hovered
              ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.94)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.82),
          border: Border.all(
            color: active
                ? colorScheme.primary
                : hovered
                ? colorScheme.primary.withValues(alpha: 0.55)
                : colorScheme.outline.withValues(alpha: 0.35),
            width: 0.8,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: colorScheme.primary.withValues(alpha: 0.28),
                    blurRadius: 6.0,
                    spreadRadius: 1.5,
                  ),
                ]
              : null,
        ),
        child: Container(
          width: _kHandleGripWidth,
          height: _kHandleGripHeight,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.all(Radius.circular(1.0)),
            color: active
                ? colorScheme.onPrimary
                : hovered
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
    );

    return IgnorePointer(
      ignoring: isHidden,
      child: AnimatedOpacity(
        opacity: isHidden ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 140),
        child: Semantics(
          label: '调整横屏分栏比例手柄，双击恢复默认',
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeLeftRight,
            onEnter: (_) {
              if (!_isHovered) {
                setState(() => _isHovered = true);
              }
            },
            onExit: (_) {
              if (_isHovered) {
                setState(() => _isHovered = false);
              }
            },
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                PanGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
                      PanGestureRecognizer.new,
                      (instance) {
                        instance
                          ..gestureSettings = const DeviceGestureSettings(
                            touchSlop: _kHandleTouchSlop,
                          )
                          ..dragStartBehavior = DragStartBehavior.down
                          ..onDown = _onPanDown
                          ..onStart = _onPanStart
                          ..onUpdate = _onPanUpdate
                          ..onEnd = _onPanEnd
                          ..onCancel = _onPanCancel;
                      },
                    ),
                DoubleTapGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      DoubleTapGestureRecognizer
                    >(
                      DoubleTapGestureRecognizer.new,
                      (instance) {
                        instance.onDoubleTap = _onDoubleTap;
                      },
                    ),
              },
              child: SizedBox.square(
                dimension: kVideoSplitHandleSize,
                child: Center(child: pill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VideoSplitPreviewOverlay extends StatelessWidget {
  const VideoSplitPreviewOverlay({
    super.key,
    required this.isDragging,
    required this.splitRatio,
    required this.metricsHolder,
    required this.colorScheme,
  });

  final ValueListenable<bool> isDragging;
  final ValueListenable<double?> splitRatio;
  final VideoSplitMetricsHolder metricsHolder;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _VideoSplitPreviewPainter(
          isDragging: isDragging,
          splitRatio: splitRatio,
          metricsHolder: metricsHolder,
          colorScheme: colorScheme,
        ),
      ),
    );
  }
}

class _VideoSplitPreviewPainter extends CustomPainter {
  _VideoSplitPreviewPainter({
    required this.isDragging,
    required this.splitRatio,
    required this.metricsHolder,
    required this.colorScheme,
  }) : super(repaint: Listenable.merge([isDragging, splitRatio]));

  final ValueListenable<bool> isDragging;
  final ValueListenable<double?> splitRatio;
  final VideoSplitMetricsHolder metricsHolder;
  final ColorScheme colorScheme;

  @override
  void paint(Canvas canvas, Size size) {
    if (!isDragging.value) return;
    final ratio = splitRatio.value;
    if (ratio == null || size.width <= 0 || size.height <= 0) return;

    final padding = metricsHolder.padding;
    final appBarHeight = metricsHolder.appBarHeight;
    final target = computeVideoSplitLayout(
      maxWidth: size.width,
      maxHeight: size.height,
      padding: padding,
      appBarHeight: appBarHeight,
      isFullScreen: false,
      splitRatio: ratio,
    );

    final primary = colorScheme.primary;
    final rawVideoRect = Rect.fromLTWH(
      padding.left,
      appBarHeight,
      math.max(0.0, target.playerWidth - padding.left),
      target.playerHeight,
    );
    if (rawVideoRect.width <= 2.0 || rawVideoRect.height <= 2.0) return;

    final videoRect = rawVideoRect.deflate(1.0);
    final borderPaint = Paint()
      ..color = primary.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRect(videoRect, borderPaint);

    final textPainter = TextPainter(
      text: TextSpan(
        text: '${(ratio * 100).round()}%',
        style: TextStyle(
          color: colorScheme.onPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    const padH = 8.0;
    const padV = 4.0;
    final badgeWidth = textPainter.width + padH * 2;
    final badgeHeight = textPainter.height + padV * 2;
    final badgeLeft = clampDouble(
      videoRect.right - badgeWidth - 8.0,
      8.0,
      math.max(8.0, size.width - badgeWidth - 8.0),
    );
    final badgeTop = clampDouble(
      videoRect.bottom - badgeHeight - 8.0,
      appBarHeight + 8.0,
      math.max(appBarHeight + 8.0, size.height - badgeHeight - 8.0),
    );
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(badgeLeft, badgeTop, badgeWidth, badgeHeight),
      const Radius.circular(6.0),
    );
    canvas.drawRRect(
      badgeRect,
      Paint()..color = primary.withValues(alpha: 0.9),
    );
    textPainter.paint(canvas, Offset(badgeLeft + padH, badgeTop + padV));
  }

  @override
  bool shouldRepaint(covariant _VideoSplitPreviewPainter oldDelegate) {
    return oldDelegate.isDragging != isDragging ||
        oldDelegate.splitRatio != splitRatio ||
        oldDelegate.metricsHolder != metricsHolder ||
        oldDelegate.colorScheme != colorScheme;
  }
}
