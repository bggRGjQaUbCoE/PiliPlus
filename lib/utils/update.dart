import 'dart:ffi' show Abi;
import 'dart:io' show Platform;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// 检查更新里「下载安装包」这一步的结局：`ready` 已拿到可直接打开的 URL，
/// `noAsset` 是「明确没有可下载资产」（调用方跳 releases 页 + toast），
/// `failed` 是异常。带 `message` 的结局都要求调用方给可见反馈。
enum UpdateDownloadStatus { ready, noAsset, failed }

class UpdateDownloadResult {
  const UpdateDownloadResult(this.status, {this.url, this.message});

  final UpdateDownloadStatus status;
  final String? url;
  final String? message;
}

abstract final class Update {
  // 检查更新
  static Future<void> checkUpdate([bool isAuto = true]) async {
    if (kDebugMode) return;
    SmartDialog.dismiss();
    try {
      final res = await Request().get(
        Api.latestApp,
        options: Options(
          headers: {'user-agent': BrowserUa.mob},
          extra: {'account': const NoAccount()},
        ),
      );
      if (res.data is Map || res.data.isEmpty) {
        if (!isAuto) {
          SmartDialog.showToast('检查更新失败，GitHub接口未返回数据，请检查网络');
        }
        return;
      }
      final data = res.data[0];
      final int latest =
          DateTime.parse(data['created_at']).millisecondsSinceEpoch ~/ 1000;
      if (BuildConfig.buildTime >= latest) {
        if (!isAuto) {
          SmartDialog.showToast('已是最新版本');
        }
      } else {
        SmartDialog.show(
          animationType: SmartAnimationType.centerFade_otherSlide,
          builder: (context) {
            final colorScheme = ColorScheme.of(context);
            Widget downloadBtn(String text, {String? ext}) => TextButton(
              onPressed: () async {
                final result = await onDownload(data, ext: ext);
                final message = result.message;
                if (message != null) SmartDialog.showToast(message);
              },
              child: Text(text),
            );
            return AlertDialog(
              title: const Text('🎉 发现新版本 '),
              content: SizedBox(
                height: 280,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${data['tag_name']}',
                        style: const TextStyle(fontSize: 20),
                      ),
                      const SizedBox(height: 8),
                      Text('${data['body']}'),
                      TextButton(
                        onPressed: () => PageUtils.launchURL(
                          '${Constants.sourceCodeUrl}/commits/main',
                        ),
                        child: Text(
                          "点此查看完整更新(即commit)内容",
                          style: TextStyle(color: colorScheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                if (isAuto)
                  TextButton(
                    onPressed: () {
                      SmartDialog.dismiss();
                      GStorage.setting.put(SettingBoxKey.autoUpdate, false);
                    },
                    child: Text(
                      '不再提醒',
                      style: TextStyle(color: colorScheme.outline),
                    ),
                  ),
                TextButton(
                  onPressed: SmartDialog.dismiss,
                  child: Text(
                    '取消',
                    style: TextStyle(color: colorScheme.outline),
                  ),
                ),
                if (Platform.isWindows) ...[
                  downloadBtn('zip', ext: 'zip'),
                  downloadBtn('exe', ext: 'exe'),
                ] else if (Platform.isLinux) ...[
                  downloadBtn('rpm', ext: 'rpm'),
                  downloadBtn('deb', ext: 'deb'),
                  downloadBtn('targz', ext: 'tar.gz'),
                ] else
                  downloadBtn('Github'),
              ],
            );
          },
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('failed to check update: $e');
    }
  }

  /// 当前运行架构在 release 资产名中的常见写法。
  /// 参照 .github/workflows 的产物命名: linux 用 arm64/amd64, windows 用 x64,
  /// android 用 arm64-v8a/armeabi-v7a/x86_64。
  static const List<String> _arm64Keywords = ['arm64', 'aarch64'];
  static const List<String> _arm32Keywords = ['armeabi-v7a'];
  static const List<String> _x64Keywords = ['x64', 'amd64', 'x86_64'];
  static const List<String> _allArchKeywords = [
    ..._arm64Keywords,
    ..._arm32Keywords,
    ..._x64Keywords,
  ];

  static List<String> _currentArchKeywords() => switch (Abi.current()) {
    Abi.androidArm64 ||
    Abi.iosArm64 ||
    Abi.linuxArm64 ||
    Abi.macosArm64 ||
    Abi.windowsArm64 => _arm64Keywords,
    Abi.androidArm => _arm32Keywords,
    Abi.androidX64 ||
    Abi.iosX64 ||
    Abi.linuxX64 ||
    Abi.macosX64 ||
    Abi.windowsX64 => _x64Keywords,
    // 其余架构(ia32/riscv)上游暂无对应资产, 只按 OS 匹配
    _ => const [],
  };

  /// 资产名里的 OS 关键词。Android 产物名是
  /// `PiliPlus_android_<version>_<abi>.apk`（`.github/workflows/build.yml`），
  /// OS 段固定 `android`，架构交给 [findAssetUrl] 的 `archKeywords` 匹配。
  /// 旧实现把 `supportedAbis.first`（如 `arm64-v8a`）当 OS 关键词，等于拿 ABI 当 OS。
  static String osKeywordFor({
    required bool isAndroid,
    required String operatingSystem,
  }) => isAndroid ? 'android' : operatingSystem;

  /// 按「OS + 架构」挑选资产下载地址。
  /// 优先级: ① 名字同时含 OS 关键词与本机架构关键词且满足 [ext];
  /// ② 回退到只满足 OS + [ext]、名字**不带别的架构**的包(兼容上游无架构名的资产);
  /// ③ 都没有返回 null, 由调用方兜底到 releases 页。
  /// 缺 arm64 资产时**不会**退到 x64 包(装上跑不起来)。
  static String? findAssetUrl(
    List<dynamic> assets, {
    required String osKeyword,
    required List<String> archKeywords,
    String? ext,
  }) {
    final unknownArch = _allArchKeywords.where(
      (keyword) => !archKeywords.contains(keyword),
    );
    String? osOnly;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = asset['name'];
      final url = asset['browser_download_url'];
      if (name is! String || url is! String || url.isEmpty) continue;
      if (!name.contains(osKeyword)) continue;
      if (ext != null && ext.isNotEmpty && !name.endsWith(ext)) continue;
      if (archKeywords.any(name.contains)) return url;
      if (unknownArch.any(name.contains)) continue;
      osOnly ??= url;
    }
    return osOnly;
  }

  /// 选包逻辑(纯函数, 不联网/不碰 UI, 供 [onDownload] 与离线单测共用)。
  /// 空 `assets` 与「无匹配资产」都返回带 `message` 的结果, 调用方据此 toast。
  static UpdateDownloadResult resolveDownloadTarget(
    Map data, {
    required String osKeyword,
    required List<String> archKeywords,
    String? ext,
  }) {
    final assets = data['assets'];
    if (assets is! List || assets.isEmpty) {
      return const UpdateDownloadResult(
        UpdateDownloadStatus.noAsset,
        message: '更新数据里没有可下载的安装包资产，已打开 releases 页',
      );
    }
    final url = findAssetUrl(
      assets,
      osKeyword: osKeyword,
      archKeywords: archKeywords,
      ext: ext,
    );
    if (url == null) {
      return UpdateDownloadResult(
        UpdateDownloadStatus.noAsset,
        message: '没有匹配 $osKeyword / $archKeywords 的安装包，已打开 releases 页',
      );
    }
    return UpdateDownloadResult(UpdateDownloadStatus.ready, url: url);
  }

  // 下载适用于当前系统的安装包
  static Future<UpdateDownloadResult> onDownload(
    Map data, {
    String? ext,
  }) async {
    SmartDialog.dismiss();
    final UpdateDownloadResult result;
    try {
      result = resolveDownloadTarget(
        data,
        osKeyword: osKeywordFor(
          isAndroid: Platform.isAndroid,
          operatingSystem: Platform.operatingSystem,
        ),
        archKeywords: _currentArchKeywords(),
        ext: ext,
      );
    } catch (e) {
      // 失败不再一律跳浏览器: 把可诊断信息留给调用方 toast。
      return UpdateDownloadResult(
        UpdateDownloadStatus.failed,
        message: '检查更新下载失败: $e',
      );
    }
    final url = result.url;
    if (url != null) {
      PageUtils.launchURL(url);
    } else if (result.status == UpdateDownloadStatus.noAsset) {
      // 只有明确没有可下载资产时才开 releases 页。
      PageUtils.launchURL('${Constants.sourceCodeUrl}/releases/latest');
    }
    return result;
  }
}
