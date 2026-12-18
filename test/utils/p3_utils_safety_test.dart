// B10 P3-utils：工具层「非法输入/不可得环境不崩」的回归（F3-14/15/16/17）。
//
// 阴性对照（把实现改回旧写法 → 本文件变红）：
// - F3-14：`isWindowModeFor` 的 null 分支改回 `!(hasWidth && hasHeight)`
//   （拿不到尺寸时反向兜底成窗口模式）⇒ 第 1 组第 1 条红；
// - F3-17：`parseDuration` 改回 `.map(int.parse)` ⇒ 第 4 组第 1 条红；
// - F3-15：`findAssetUrl` 去掉「异架构不作回退」判断 ⇒ 第 3 组第 1 条红；
// - F3-16：`subscribeRouteAware` 改回 `route as GetPageRoute` ⇒ 第 2 组红。

import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/update.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get_navigation/src/routes/default_route.dart'
    show GetPageRoute;

class _FakeRouteAware implements RouteAware {
  @override
  void didPopNext() {}

  @override
  void didPushNext() {}

  @override
  void didPop() {}

  @override
  void didPush() {}
}

void main() {
  group('F3-14 尺寸不可得时判「非窗口模式」', () {
    test('maxWidth/maxHeight 为 null（拿不到屏幕尺寸）⇒ isWindowMode false', () {
      expect(
        MaxScreenSize.isWindowModeFor(
          width: 1080,
          height: 2400,
          maxWidth: null,
          maxHeight: null,
        ),
        isFalse,
        reason: '未知尺寸要按全屏处理（保留 padding.top），不能兜底成窗口模式',
      );
      // 只缺一侧同样是「不可得」
      expect(
        MaxScreenSize.isWindowModeFor(
          width: 1080,
          height: 2400,
          maxWidth: 1080,
          maxHeight: null,
        ),
        isFalse,
      );
    });

    test('尺寸可得时仍按「不等于最大屏尺寸」判窗口模式', () {
      expect(
        MaxScreenSize.isWindowModeFor(
          width: 1000,
          height: 700,
          maxWidth: 1080,
          maxHeight: 2400,
        ),
        isTrue,
      );
      expect(
        MaxScreenSize.isWindowModeFor(
          width: 1080,
          height: 2400,
          maxWidth: 1080,
          maxHeight: 2400,
        ),
        isFalse,
      );
    });
  });

  group('F3-16 路由不是 GetPageRoute 时跳过订阅，不强转崩', () {
    test('route 为 null / MaterialPageRoute ⇒ 返回 false 并留跳过标记，不抛', () {
      final aware = _FakeRouteAware();
      expect(subscribeRouteAware(aware, null), isFalse);
      expect(lastSubscribeSkipped, isTrue);

      final materialRoute = MaterialPageRoute<void>(
        builder: (_) => const SizedBox.shrink(),
      );
      expect(subscribeRouteAware(aware, materialRoute), isFalse);
      expect(lastSubscribeSkipped, isTrue);
    });

    test('route 为 GetPageRoute ⇒ 真订阅（返回 true）', () {
      final aware = _FakeRouteAware();
      final pageRoute = GetPageRoute<void>(
        page: () => const SizedBox.shrink(),
      );
      expect(subscribeRouteAware(aware, pageRoute), isTrue);
      expect(lastSubscribeSkipped, isFalse);
      routeObserver.unsubscribe(aware);
    });
  });

  group('F3-15 更新器：空 assets 有可见出口，异架构资产不作回退', () {
    test('assets 为空 / 非 List ⇒ noAsset 且带 message（不再是点了没反应）', () {
      final empty = Update.resolveDownloadTarget(
        {'assets': <dynamic>[]},
        osKeyword: 'android',
        archKeywords: const ['arm64'],
      );
      expect(empty.status, UpdateDownloadStatus.noAsset);
      expect(empty.message, isNotNull);
      expect(empty.message, isNotEmpty);

      final missing = Update.resolveDownloadTarget(
        {'assets': null},
        osKeyword: 'android',
        archKeywords: const ['arm64'],
      );
      expect(missing.status, UpdateDownloadStatus.noAsset);
      expect(missing.message, isNotNull);
    });

    test('缺 arm64 资产时不会退到 x64 包', () {
      final onlyX64 = [
        {
          'name': 'PiliPlus_android_1.2.3_x86_64.apk',
          'browser_download_url': 'https://example.invalid/x64.apk',
        },
      ];
      expect(
        Update.findAssetUrl(
          onlyX64,
          osKeyword: 'android',
          archKeywords: const ['arm64', 'aarch64'],
        ),
        isNull,
        reason: 'arm64 设备装不了 x64 包，宁可回 releases 页',
      );
      expect(
        Update.resolveDownloadTarget(
          {'assets': onlyX64},
          osKeyword: 'android',
          archKeywords: const ['arm64', 'aarch64'],
        ).status,
        UpdateDownloadStatus.noAsset,
      );
    });

    test('命中本机架构优先，无架构名的资产仍可作回退', () {
      final assets = [
        {
          'name': 'PiliPlus_android_1.2.3_x86_64.apk',
          'browser_download_url': 'https://example.invalid/x64.apk',
        },
        {
          'name': 'PiliPlus_android_1.2.3_arm64-v8a.apk',
          'browser_download_url': 'https://example.invalid/arm64.apk',
        },
      ];
      expect(
        Update.findAssetUrl(
          assets,
          osKeyword: 'android',
          archKeywords: const ['arm64', 'aarch64'],
        ),
        'https://example.invalid/arm64.apk',
      );

      final archless = [
        {
          'name': 'PiliPlus_android_1.2.3.apk',
          'browser_download_url': 'https://example.invalid/any.apk',
        },
      ];
      expect(
        Update.findAssetUrl(
          archless,
          osKeyword: 'android',
          archKeywords: const ['arm64', 'aarch64'],
        ),
        'https://example.invalid/any.apk',
      );
    });

    test('arm32 设备仍按 armeabi-v7a 选包，不会误取 arm64/x64 包', () {
      final assets = [
        {
          'name': 'PiliPlus_android_1.2.3_arm64-v8a.apk',
          'browser_download_url': 'https://example.invalid/arm64.apk',
        },
        {
          'name': 'PiliPlus_android_1.2.3_armeabi-v7a.apk',
          'browser_download_url': 'https://example.invalid/arm32.apk',
        },
      ];
      expect(
        Update.findAssetUrl(
          assets,
          osKeyword: 'android',
          archKeywords: const ['armeabi-v7a'],
        ),
        'https://example.invalid/arm32.apk',
      );
    });

    test('Android 用 OS 关键词 android，不拿 ABI 当 OS 关键词', () {
      final osKeyword = Update.osKeywordFor(
        isAndroid: true,
        operatingSystem: 'android',
      );
      expect(osKeyword, 'android');
      expect(osKeyword.contains('arm64-v8a'), isFalse);
      expect(osKeyword.contains('x86_64'), isFalse);
    });
  });

  group('F3-17 非法时长/文件名输入不抛到调用方', () {
    test('parseDuration 非纯数字或多段 ⇒ 0', () {
      expect(DurationUtils.parseDuration('abc'), 0);
      expect(DurationUtils.parseDuration('1:2:3:4'), 0);
      expect(DurationUtils.parseDuration('1::2'), 0);
      expect(DurationUtils.parseDuration('01:ab'), 0);
      expect(DurationUtils.parseDuration('-1:30'), 0);
      expect(DurationUtils.parseDuration(null), 0);
      expect(DurationUtils.parseDuration(''), 0);
    });

    test('parseDuration 合法输入语义不变', () {
      expect(DurationUtils.parseDuration('42'), 42);
      expect(DurationUtils.parseDuration('1:02'), 62);
      expect(DurationUtils.parseDuration('01:02:03'), 3723);
      expect(DurationUtils.parseDuration('1：02'), 62);
    });

    test('formatDuration 负值 clamp 到 00:00', () {
      expect(DurationUtils.formatDuration(-5), '00:00');
      expect(DurationUtils.formatDuration(-5.5), '00:00');
      expect(DurationUtils.formatDuration(null), '00:00');
      expect(DurationUtils.formatDuration(65), '01:05');
    });

    test('getFileName 无分隔符不抛', () {
      expect(Utils.getFileName('no-slash'), 'no-slash');
      expect(Utils.getFileName('no-slash', fileExt: false), 'no-slash');
      expect(
        Utils.getFileName('https://example.invalid/a/b/c.mp4'),
        'c.mp4',
      );
    });
  });
}
