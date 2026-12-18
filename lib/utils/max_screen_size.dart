import 'dart:io' show Platform;

import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';

abstract final class MaxScreenSize {
  static int? _maxWidth;
  static int? _maxHeight;

  static void init() {
    _initScreenSize();
    if (AndroidHelper.isFoldable) {
      final func = Runnable.implement($Runnable(run: _initScreenSize));
      AndroidHelper$ToDart.onConfigurationChanged = func;
      func.release();
    }
  }

  static void _initScreenSize() {
    final size = PiliAndroidHelper.maxScreenSize();
    if (size != null) {
      _maxWidth = size.$1;
      _maxHeight = size.$2;
    }
  }

  static bool isWindowMode({required num width, required num height}) {
    if (!Platform.isAndroid) return false;
    return isWindowModeFor(
      width: width,
      height: height,
      maxWidth: _maxWidth,
      maxHeight: _maxHeight,
    );
  }

  /// 纯判定（无 `Platform` 依赖，供离线单测与 [isWindowMode] 共用）。
  ///
  /// 尺寸不可得（任一侧为 null，`_initScreenSize` 拿不到 `maxScreenSize`）时
  /// 判「非窗口模式」：未知尺寸下按全屏处理、保留 `padding.top`，
  /// 而不是反向兜底成窗口模式把控制条压到状态栏下。
  static bool isWindowModeFor({
    required num width,
    required num height,
    required int? maxWidth,
    required int? maxHeight,
  }) {
    if (maxWidth == null || maxHeight == null) return false;
    final w = width.round();
    final h = height.round();
    final hasWidthMatch = w == maxWidth || w == maxHeight;
    final hasHeightMatch = h == maxWidth || h == maxHeight;
    return !(hasWidthMatch && hasHeightMatch);
  }
}
