import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/utils/bili_colors.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:material_ui/material_ui.dart';

const _kLikeRingDuration = Duration(seconds: 3);
const _kLikeButtonSize = 34.0;
const _kLikeIconSize = 22.0;
const _kLikeRingStrokeWidth = 2.0;
const _kLikeIconColor = Color(0xFFEEEEEE);

class LiveLikeButton extends StatefulWidget {
  const LiveLikeButton({
    super.key,
    required this.isLoggedIn,
    required this.onNotLogin,
    required this.onLikePressStart,
    required this.onLikeTap,
    required this.onLikeGestureCancel,
    required this.onLikeLongPress,
  });

  final bool isLoggedIn;
  final VoidCallback onNotLogin;
  final VoidCallback onLikePressStart;
  final VoidCallback onLikeTap;
  final VoidCallback onLikeGestureCancel;
  final VoidCallback onLikeLongPress;

  @override
  State<LiveLikeButton> createState() => LiveLikeButtonState();
}

class LiveLikeButtonState extends State<LiveLikeButton>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _ringController = AnimationController(
    vsync: this,
    duration: _kLikeRingDuration,
  )..addListener(_onRingProgress);

  Timer? _longPressTimer;
  bool _isPointerDown = false;
  bool _isLongPress = false;
  bool _didTrigger = false;

  double get ringProgress => _ringController.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant LiveLikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLoggedIn && !widget.isLoggedIn) {
      cancelInteraction();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      cancelInteraction();
    }
  }

  void _cancelLongPressTimer() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  void _onRingProgress() {
    if (_ringController.value < 1 ||
        !_isPointerDown ||
        _didTrigger ||
        !widget.isLoggedIn) {
      return;
    }
    _didTrigger = true;
    _isLongPress = true;
    _cancelLongPressTimer();
    widget.onLikeLongPress();
  }

  void _onTapDown(TapDownDetails _) {
    if (!widget.isLoggedIn || _isPointerDown) {
      return;
    }
    _cancelLongPressTimer();
    _isPointerDown = true;
    _isLongPress = false;
    _didTrigger = false;
    widget.onLikePressStart();
    _ringController.forward(from: 0);
    _longPressTimer = Timer(kLongPressTimeout, () {
      if (mounted && _isPointerDown && !_didTrigger) {
        _isLongPress = true;
      }
    });
  }

  void _onTapUp(TapUpDetails _) {
    if (!_isPointerDown) {
      return;
    }
    final didTrigger = _didTrigger;
    final isLongPress = _isLongPress;
    _finishPress();
    if (didTrigger) {
      _ringController.value = 0;
      return;
    }
    if (isLongPress) {
      widget.onLikeGestureCancel();
    } else {
      widget.onLikeTap();
    }
    _retractRing();
  }

  void _onTapCancel() {
    if (!_isPointerDown) {
      return;
    }
    final didTrigger = _didTrigger;
    final isLongPress = _isLongPress;
    _finishPress();
    if (didTrigger) {
      _ringController.value = 0;
      return;
    }
    if (isLongPress) {
      widget.onLikeGestureCancel();
    } else {
      widget.onLikeTap();
    }
    _retractRing();
  }

  void _finishPress() {
    _cancelLongPressTimer();
    _isPointerDown = false;
    _isLongPress = false;
    _didTrigger = false;
  }

  void _retractRing() {
    final microseconds =
        (_kLikeRingDuration.inMicroseconds * _ringController.value).round();
    if (microseconds <= 0) {
      _ringController.value = 0;
      return;
    }
    _ringController.animateBack(
      0,
      duration: Duration(microseconds: microseconds),
      curve: Curves.linear,
    );
  }

  void cancelInteraction() {
    if (!_isPointerDown) {
      return;
    }
    final didTrigger = _didTrigger;
    _finishPress();
    if (didTrigger) {
      _ringController.value = 0;
    } else {
      widget.onLikeGestureCancel();
      _retractRing();
    }
  }

  static WidgetStateProperty<Color?>? _overlayColor(ColorScheme colorScheme) {
    return WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      final color = states.contains(WidgetState.selected)
          ? colorScheme.primary
          : colorScheme.onSurfaceVariant;
      if (states.contains(WidgetState.pressed)) {
        return color.withValues(alpha: 0.1);
      } else if (states.contains(WidgetState.hovered)) {
        return color.withValues(alpha: 0.08);
      } else if (states.contains(WidgetState.focused)) {
        return color.withValues(alpha: 0.1);
      } else {
        return Colors.transparent;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = widget.isLoggedIn;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        overlayColor: _overlayColor(ColorScheme.of(context)),
        customBorder: const CircleBorder(),
        onTap: isLoggedIn ? null : widget.onNotLogin,
        onTapDown: isLoggedIn ? _onTapDown : null,
        onTapUp: isLoggedIn ? _onTapUp : null,
        onTapCancel: isLoggedIn ? _onTapCancel : null,
        child: SizedBox.square(
          dimension: _kLikeButtonSize,
          child: CustomPaint(
            foregroundPainter: _LikeRingPainter(animation: _ringController),
            child: const Center(
              child: Icon(
                size: _kLikeIconSize,
                color: _kLikeIconColor,
                Icons.thumb_up_off_alt,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelLongPressTimer();
    _ringController
      ..removeListener(_onRingProgress)
      ..dispose();
    super.dispose();
  }
}

class _LikeRingPainter extends CustomPainter {
  _LikeRingPainter({required this.animation}) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final progress = animation.value;
    if (progress <= 0) {
      return;
    }
    final radius =
        (math.min(size.width, size.height) - _kLikeRingStrokeWidth) / 2;
    final paint = Paint()
      ..color = BiliColors.pinkLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = _kLikeRingStrokeWidth;
    canvas.drawArc(
      Rect.fromCircle(center: size.center(Offset.zero), radius: radius),
      -math.pi / 2,
      -math.pi * 2 * progress,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _LikeRingPainter oldDelegate) {
    return oldDelegate.animation != animation;
  }
}
