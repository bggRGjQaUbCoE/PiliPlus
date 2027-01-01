import 'dart:io' show Platform;

import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/services.dart';

/// 开机自启。
///
/// 用户意图存在 Hive（[SettingBoxKey.autoStart]），真实状态在 Windows
/// 注册表 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 的
/// `PiliPlus` 值里。两者可能不一致（例如用户在任务管理器里禁用了
/// 启动项），所以启动时以系统实际状态为准回填设置项。
abstract final class AutoStart {
  static const _channel = MethodChannel('com.example.piliplus/window');

  /// 开机自启时携带的启动参数。
  ///
  /// 原生侧写入注册表时也使用这个参数，两边必须一致。
  static const startupArgument = '--startup';

  /// 同步开机自启状态，应在应用启动时调用一次。
  static Future<void> sync() async {
    if (!Platform.isWindows) return;
    try {
      final actual =
          await _channel.invokeMethod<bool>('isAutoStartEnabled') ?? false;
      final stored = GStorage.setting.get(
        SettingBoxKey.autoStart,
        defaultValue: false,
      );
      if (actual != stored) {
        // 系统实际状态为准回填设置项。
        await GStorage.setting.put(SettingBoxKey.autoStart, actual);
      }
    } catch (_) {
      // 读取失败时保持原样，不影响应用运行。
    }
  }

  /// 设置开机自启。
  static Future<void> setEnabled(bool enabled) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<void>('setAutoStart', enabled);
    } catch (_) {
      // 原生侧不支持时静默忽略。
    }
    await GStorage.setting.put(SettingBoxKey.autoStart, enabled);
  }
}
