import 'dart:io';

import 'package:PiliPlus/models/common/bar_hide_type.dart';
import 'package:PiliPlus/models/common/mine_tab_type.dart';
import 'package:PiliPlus/models/common/msg/msg_unread_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/common/theme/theme_type.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' show Size;

/// `Pref` 的「按下标解码枚举」路径对坏值的健壮性（Batch4 B3-01 ≡ F3-04、F3-02）。
///
/// 坏值来源：导入归档、跨版本枚举增删导致的历史 index 漂移、手改 hive。它们已经
/// 落盘 ⇒ 每次启动都会在 getter 里复现 `RangeError`/`TypeError`，而设置页在主壳
/// 内 ⇒ 用户无法从 UI 自愈。因此断言「回默认值而不是抛」。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `Pref._atIndex` 去掉范围判断（恢复 `values[raw]`）：第一~三组红；
/// - `Pref.sanitizeEnumIndexPrefs` 不再过滤 List 元素：第四组 `navBarSort` 红；
/// - `Pref.windowSize` 恢复 `fromCast<double>()` + `size[0]/size[1]`：第五组红；
/// - `GStorage.importAllJsonSettings` 去掉 `is Map` 判断与清洗：第六组红。
void main() {
  late Directory tempDir;
  late Box<dynamic> setting;
  late Box<dynamic> video;
  late Box<dynamic> localCache;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-lane-s-pref-');
    Hive.init(tempDir.path);
    setting = await Hive.openBox<dynamic>('setting');
    video = await Hive.openBox<dynamic>('video');
    localCache = await Hive.openBox<dynamic>('localCache');
    // `Pref` 的静态箱只读 GStorage 的字段，测试注入后即可纯 Dart 驱动生产 getter。
    GStorage.setting = setting;
    GStorage.video = video;
    GStorage.localCache = localCache;
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await setting.clear();
    await video.clear();
  });

  group('越界/错类型的枚举下标回落默认值', () {
    test('memberTab / barHideType 越界不抛', () {
      setting
        ..put(SettingBoxKey.memberTab, 999)
        ..put(SettingBoxKey.barHideType, 99);

      expect(Pref.memberTab.name, 'def');
      expect(Pref.barHideType, BarHideType.sync);
    });

    test('themeMode / themeType 越界与错类型都回默认', () {
      setting.put(SettingBoxKey.themeMode, 99);
      expect(Pref.themeType, ThemeType.system);
      expect(Pref.themeMode.name, 'system');

      setting.put(SettingBoxKey.themeMode, 'dark');
      expect(Pref.themeType, ThemeType.system);
      expect(Pref.themeMode.name, 'system');
    });

    test('defaultHomePage 越界回首页（主壳 navBar 崩点）', () {
      setting.put(SettingBoxKey.defaultHomePage, 999);

      expect(Pref.defaultHomePageIndex, NavigationBarType.home.index);
      expect(Pref.defaultHomePage, NavigationBarType.home);
    });

    test('根 build 可达的三个解码点都不抛', () {
      // schemeVariant / pageTransition / appFontWeight 在 MyApp.build 里读，
      // 越界会让根 widget 构建失败（设置页也进不去）。
      setting
        ..put(SettingBoxKey.schemeVariant, 999)
        ..put(SettingBoxKey.pageTransition, 999)
        ..put(SettingBoxKey.appFontWeightV2, 999)
        ..put('appFontWeight', 999);

      expect(() => Pref.schemeVariant, returnsNormally);
      expect(() => Pref.pageTransition, returnsNormally);
      expect(Pref.appFontWeight.value, 400);
    });

    test('错类型（Map/String）当 int 用也不抛', () {
      setting
        ..put(SettingBoxKey.memberTab, 'x')
        ..put(SettingBoxKey.pageTransition, [1, 2])
        ..put(SettingBoxKey.superChatType, {'index': 1})
        ..put(SettingBoxKey.followOrderType, true);

      expect(Pref.memberTab.name, 'def');
      expect(Pref.pageTransition.name, 'native');
      expect(Pref.superChatType.name, 'valid');
      expect(Pref.followOrderType.name, 'def');
    });

    test('集合类下标键逐元素过滤', () {
      setting
        ..put(SettingBoxKey.mineTabs, [999])
        ..put(SettingBoxKey.msgUnReadTypeV2, [999]);
      expect(Pref.mineTabs, MineTabType.kDefault);
      expect(Pref.msgUnReadTypeV2, MsgUnReadType.values.toSet());

      setting
        ..put(SettingBoxKey.mineTabs, [0, 999])
        ..put(SettingBoxKey.msgUnReadTypeV2, [1, 'x']);
      expect(Pref.mineTabs, {MineTabType.favorite});
      expect(Pref.msgUnReadTypeV2, {MsgUnReadType.reply});

      // 空列表是合法值（用户在设置里全不选），不能被升级成默认集合。
      setting
        ..put(SettingBoxKey.mineTabs, <int>[])
        ..put(SettingBoxKey.msgUnReadTypeV2, <int>[]);
      expect(Pref.mineTabs, isEmpty);
      expect(Pref.msgUnReadTypeV2, isEmpty);
    });
  });

  group('落盘清洗（sanitizeEnumIndexPrefs）', () {
    test('navBarSort 这类被消费方直接读箱的 List 必须逐元素洗掉', () {
      setting
        ..put(SettingBoxKey.navBarSort, [999, 2])
        ..put(SettingBoxKey.defaultHomePage, 42);

      Pref.sanitizeEnumIndexPrefs();

      expect(setting.get(SettingBoxKey.navBarSort), [2]);
      expect(setting.containsKey(SettingBoxKey.defaultHomePage), isFalse);
    });

    test('整条都非法时删键（消费方回落到全量默认）', () {
      setting
        ..put(SettingBoxKey.navBarSort, [999])
        ..put(SettingBoxKey.mineTabs, 'not-a-list');

      Pref.sanitizeEnumIndexPrefs();

      expect(setting.containsKey(SettingBoxKey.navBarSort), isFalse);
      expect(setting.containsKey(SettingBoxKey.mineTabs), isFalse);
      expect(Pref.mineTabs, MineTabType.kDefault);
    });

    test('合法值不动（不白白改写用户设置）', () {
      setting
        ..put(SettingBoxKey.navBarSort, [0, 1, 2])
        ..put(SettingBoxKey.memberTab, 1)
        ..put(SettingBoxKey.pageTransition, 2);

      Pref.sanitizeEnumIndexPrefs();

      expect(setting.get(SettingBoxKey.navBarSort), [0, 1, 2]);
      expect(setting.get(SettingBoxKey.memberTab), 1);
      expect(setting.get(SettingBoxKey.pageTransition), 2);
    });
  });

  group('windowSize / windowPosition（F3-02）', () {
    test('长度不足、非 num、越界、非正都回默认尺寸', () {
      for (final bad in <dynamic>[
        [634],
        <dynamic>[],
        ['a', 'b'],
        [0, 0],
        [-1, -1],
        [99999, 300],
        [double.nan, 300],
        {'width': 634, 'height': 966},
        '634x966',
      ]) {
        setting.put(SettingBoxKey.windowSize, bad);
        expect(
          Pref.windowSize,
          const Size(1180.0, 720.0),
          reason: '坏值 $bad 应回默认尺寸',
        );
      }
    });

    test('合法的 int 列表也接受（旧版本写过 int）', () {
      setting.put(SettingBoxKey.windowSize, [634, 966]);
      expect(Pref.windowSize, const Size(634.0, 966.0));

      setting.put(SettingBoxKey.windowSize, [634.5, 966.25]);
      expect(Pref.windowSize, const Size(634.5, 966.25));
    });

    test('windowPosition 坏值回 null（由 calcWindowPosition 居中）', () {
      setting.put(SettingBoxKey.windowPosition, ['x', 1]);
      expect(Pref.windowPosition, isNull);

      setting.put(SettingBoxKey.windowPosition, [12, 34]);
      expect(Pref.windowPosition, [12.0, 34.0]);
    });
  });

  group('导入归档（GStorage.importAllJsonSettings）', () {
    test('越界值导入后立刻清洗，不抛异常', () async {
      await GStorage.importAllJsonSettings({
        'setting': <String, dynamic>{
          SettingBoxKey.mineTabs: [999],
          SettingBoxKey.navBarSort: [999, 1],
          SettingBoxKey.windowSize: ['a', 'b'],
          SettingBoxKey.memberTab: 77,
        },
      });

      expect(setting.containsKey(SettingBoxKey.mineTabs), isFalse);
      expect(setting.get(SettingBoxKey.navBarSort), [1]);
      expect(setting.containsKey(SettingBoxKey.memberTab), isFalse);
      expect(Pref.mineTabs, MineTabType.kDefault);
      expect(Pref.memberTab.name, 'def');
      expect(Pref.windowSize, const Size(1180.0, 720.0));
    });

    test('箱内容不是 Map 时整箱跳过而不是抛', () async {
      await setting.put(SettingBoxKey.memberTab, 2);

      await expectLater(
        GStorage.importAllJsonSettings({
          'setting': 'oops',
          'video': <dynamic>[1, 2],
        }),
        completes,
      );
      // 跳过导入 ⇒ 原有设置保持原样，不被半途 clear 掉。
      expect(setting.get(SettingBoxKey.memberTab), 2);
    });
  });
}
