import 'dart:async';

import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _kLikeButtonSize = 28.0;
const _kLikeIconSize = 22.0;
const _kLikeRingStrokeWidth = 1.6;
const _kLikeIconColor = Color(0xFFEEEEEE);
const _kLikeRingDuration = Duration(milliseconds: 1200);
const _kLikeReverseDuration = Duration(milliseconds: 400);
const _kMobilePressDelay = Duration(milliseconds: 200);
const _kDesktopPressDelay = Duration(milliseconds: 255);

class LiveLikeButton extends StatefulWidget {
  const LiveLikeButton({
    super.key,
    required this.isLoggedIn,
    required this.onNotLogin,
    required this.onLikePressStart,
    required this.onLikeTap,
    required this.onLikeGestureCancel,
    required this.onLikeLongPress,
    this.pressDelay,
  });

  final bool isLoggedIn;
  final VoidCallback onNotLogin;
  final VoidCallback onLikePressStart;
  final VoidCallback onLikeTap;
  final VoidCallback onLikeGestureCancel;
  final VoidCallback onLikeLongPress;

  /// Overrides the video triple press delay; null follows the platform.
  final Duration? pressDelay;

  @override
  State<LiveLikeButton> createState() => LiveLikeButtonState();
}

class LiveLikeButtonState extends State<LiveLikeButton>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _ringController = AnimationController(
    vsync: this,
    duration: _kLikeRingDuration,
    reverseDuration: _kLikeReverseDuration,
  );
  late final Animation<double> _ringAnimation = _ringController.drive(
    CurveTween(curve: Curves.easeInOut),
  );

  Timer? _pressTimer;
  bool _isPointerDown = false;
  bool _didTrigger = false;

  double get ringProgress => _ringAnimation.value;

  Duration get _pressDelay =>
      widget.pressDelay ??
      (PlatformUtils.isMobile ? _kMobilePressDelay : _kDesktopPressDelay);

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

  void _cancelPressTimer() {
    _pressTimer?.cancel();
    _pressTimer = null;
  }

  void _onPressTimer() {
    if (!mounted || !_isPointerDown) {
      return;
    }
    _pressTimer = null;
    HapticFeedback.lightImpact();
    _ringController.forward().whenComplete(() {
      if (!mounted) {
        return;
      }
      _ringController.reset();
      _didTrigger = true;
      widget.onLikeLongPress();
    });
  }

  void _onTapDown(TapDownDetails _) {
    if (!widget.isLoggedIn || _isPointerDown) {
      return;
    }
    _cancelPressTimer();
    _isPointerDown = true;
    _didTrigger = false;
    widget.onLikePressStart();
    _pressTimer = Timer(_pressDelay, _onPressTimer);
  }

  void _onTapUp(TapUpDetails _) {
    _finishPress(isTapUp: true);
  }

  void _onTapCancel() {
    _finishPress(isTapUp: false);
  }

  void _finishPress({required bool isTapUp}) {
    if (!_isPointerDown) {
      return;
    }
    final status = _ringController.status;
    final isTimerPending = _pressTimer != null;
    final didTrigger = _didTrigger;
    _cancelPressTimer();
    _isPointerDown = false;
    _didTrigger = false;
    if (status == AnimationStatus.forward) {
      widget.onLikeGestureCancel();
      _ringController.reverse();
    } else if (isTimerPending) {
      if (isTapUp) {
        widget.onLikeTap();
      } else {
        widget.onLikeGestureCancel();
      }
    } else if (!didTrigger) {
      widget.onLikeGestureCancel();
    }
  }

  void cancelInteraction() {
    if (!_isPointerDown) {
      return;
    }
    final status = _ringController.status;
    final didTrigger = _didTrigger;
    _cancelPressTimer();
    _isPointerDown = false;
    _didTrigger = false;
    if (status == AnimationStatus.forward) {
      widget.onLikeGestureCancel();
      _ringController.reverse();
    } else if (!didTrigger) {
      widget.onLikeGestureCancel();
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
    final colorScheme = ColorScheme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        overlayColor: _overlayColor(colorScheme),
        customBorder: const CircleBorder(),
        onTap: isLoggedIn ? null : widget.onNotLogin,
        onTapDown: isLoggedIn ? _onTapDown : null,
        onTapUp: isLoggedIn ? _onTapUp : null,
        onTapCancel: isLoggedIn ? _onTapCancel : null,
        child: SizedBox.square(
          dimension: _kLikeButtonSize,
          child: TripleWidget(
            size: _kLikeButtonSize,
            color: colorScheme.primary,
            strokeWidth: _kLikeRingStrokeWidth,
            animation: _ringAnimation,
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
    _cancelPressTimer();
    _ringController.dispose();
    super.dispose();
  }
}
