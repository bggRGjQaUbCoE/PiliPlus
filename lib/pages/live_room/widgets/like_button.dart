import 'dart:async';

import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:get/get_rx/src/rx_types/rx_types.dart';
import 'package:get/get_state_manager/src/rx_flutter/rx_obx_widget.dart';
import 'package:material_ui/material_ui.dart';

const kLiveBtnSize = 34.0;
const kLiveBtnIconSize = 22.0;
const _kLikeRingStrokeWidth = 1.6;
const kLiveIconColor = Color(0xFFEEEEEE);
const _kLikeRingDuration = Duration(milliseconds: 1200);
const _kLikeReverseDuration = Duration(milliseconds: 400);
const _kMobilePressDelay = Duration(milliseconds: 200);
const _kDesktopPressDelay = Duration(milliseconds: 255);
final _pressDelay = PlatformUtils.isMobile
    ? _kMobilePressDelay
    : _kDesktopPressDelay;
const _likeBatchDelay = Duration(milliseconds: 800);
const _longPressLikeCount = 30;

class LiveLikeButton extends StatefulWidget {
  const LiveLikeButton({
    super.key,
    required this.liveController,
  });

  final LiveRoomController liveController;

  @override
  State<LiveLikeButton> createState() => LiveLikeButtonState();
}

class LiveLikeButtonState extends State<LiveLikeButton>
    with SingleTickerProviderStateMixin {
  AnimationController? _animController;
  AnimationController get animController =>
      _animController ??= AnimationController(
        vsync: this,
        duration: _kLikeRingDuration,
        reverseDuration: _kLikeReverseDuration,
      );
  Animation<double>? _animation;
  Animation<double> get animation =>
      _animation ??= animController.drive(CurveTween(curve: Curves.easeInOut));

  late final _liveController = widget.liveController;
  late final _isLogin = kDebugMode || _liveController.isMainLogin;

  Timer? _clickTimer;
  Timer? _longPressTimer;
  late final _likeClickTime = RxInt(0);

  void _stopClickTimer() {
    _clickTimer?.cancel();
    _clickTimer = null;
  }

  void _stopLongPressTimer() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  void _onLongPress() {
    if (!mounted) return;
    HapticFeedback.lightImpact();
    animController.forward().whenComplete(_onLongPressLike);
  }

  void _onLongPressLike() {
    if (!mounted) return;
    animController.reset();
    _liveController.onLike(_longPressLikeCount);
  }

  void _onTapDown(_) {
    _stopClickTimer();
    if (_likeClickTime.rawValue == 0) {
      _stopLongPressTimer();
      _longPressTimer = Timer(_pressDelay, _onLongPress);
    }
  }

  void _onTapEnd([TapUpDetails? details]) {
    if (_longPressTimer == null) {
      _onClick();
    } else if (animController.status == .forward) {
      animController.reverse();
    } else if (_longPressTimer != null && _longPressTimer!.tick == 0) {
      _stopLongPressTimer();
      if (details != null) {
        _onClick();
      }
    }
  }

  void _onClick() {
    _likeClickTime.value++;
    _clickTimer ??= Timer(_likeBatchDelay, _onClickLike);
  }

  void _onClickLike() {
    if (!mounted) return;
    _likeClickTime.value = 0;
    _liveController.onLike(_likeClickTime.rawValue);
  }

  @override
  void dispose() {
    _stopClickTimer();
    _stopLongPressTimer();
    _animController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final child = Material(
      type: .transparency,
      child: InkWell(
        customBorder: const CircleBorder(),
        overlayColor: _overlayColor(colorScheme),
        onTap: _isLogin ? null : _liveController.toastNotLogin,
        onTapDown: _isLogin ? _onTapDown : null,
        onTapUp: _isLogin ? _onTapEnd : null,
        onTapCancel: _isLogin ? _onTapEnd : null,
        child: TripleWidget(
          size: kLiveBtnSize,
          animation: animation,
          color: colorScheme.primary,
          strokeWidth: _kLikeRingStrokeWidth,
          child: const Icon(
            size: kLiveBtnIconSize,
            color: kLiveIconColor,
            Icons.thumb_up_off_alt,
          ),
        ),
      ),
    );
    if (_isLogin) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            left: 30,
            top: -12,
            child: Obx(() {
              final likeClickTime = _likeClickTime.value;
              if (likeClickTime == 0) return const SizedBox.shrink();
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Text(
                  key: ValueKey(likeClickTime),
                  'x$likeClickTime',
                  style: TextStyle(
                    fontSize: 16,
                    color: colorScheme.isDark
                        ? colorScheme.primary
                        : colorScheme.inversePrimary,
                  ),
                ),
              );
            }),
          ),
        ],
      );
    }
    return child;
  }

  static WidgetStateProperty<Color?>? _overlayColor(ColorScheme colorScheme) {
    return WidgetStateProperty.resolveWith((states) {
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
}
