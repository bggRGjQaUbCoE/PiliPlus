import 'dart:io';

import 'package:PiliPlus/pages/common/dyn/common_dyn_controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 设置项启动期快照（`late final` Pref）改现读 getter 回归测试。
///
/// 覆盖：
/// - `CommonDynController.showDynActionBar`、`UgcIntroController.showArgueMsg`、
///   `PlPlayerController.enableTapDm`/`mergeDanmaku` 改 getter，不再在构造期缓存；
/// - `PlDanmakuController._mergeDanmaku` 不再构造器快照，按需读取播放器开关；
/// - `ugc/view.dart` 监听 `SettingBoxKey.showArgueMsg` 并在 dispose 取消订阅；
/// - 行为用例：向真实本地 Hive setting 箱写入新值后，已在内存中的控制器 getter
///   即时读到新值。
///
/// 阴性对照（改回旧写法本文件变红）：
/// - 恢复任意 `late final xxx = Pref.xxx;` 或 `final bool _mergeDanmaku;`：源码断言变红；
/// - 去掉 `ugc/view.dart` 的 watch 或 cancel：源码断言变红；
/// - 行为用例：若 getter 缓存了构造期值，写箱后读取仍为旧值而失败。
class _ProbeDynController extends CommonDynController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _read(String path) => File(path).readAsStringSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('源码契约：四处设置项现读 Pref', () {
    final dynSrc = _read('lib/pages/common/dyn/common_dyn_controller.dart');
    final playerSrc = _read('lib/plugin/pl_player/controller.dart');
    final danmakuSrc = _read('lib/pages/danmaku/controller.dart');
    final ugcCtrlSrc = _read(
      'lib/pages/video/introduction/ugc/controller.dart',
    );
    final ugcViewSrc = _read('lib/pages/video/introduction/ugc/view.dart');

    test('showDynActionBar 改为 getter，不再 late final 缓存', () {
      expect(
        RegExp(r'late final\s+showDynActionBar\s*=').hasMatch(dynSrc),
        isFalse,
      );
      expect(
        dynSrc,
        contains('bool get showDynActionBar => Pref.showDynActionBar;'),
      );
    });

    test('enableTapDm/mergeDanmaku 改为 getter（保留 isMobile 语义）', () {
      final cachedRe = RegExp(
        r'late final\s+[^;\n]*\b(enableTapDm|mergeDanmaku)\s*=',
      );
      expect(cachedRe.hasMatch(playerSrc), isFalse);
      expect(
        playerSrc,
        contains(
          'bool get enableTapDm => PlatformUtils.isMobile && Pref.enableTapDm;',
        ),
      );
      expect(
        playerSrc,
        contains('bool get mergeDanmaku => Pref.mergeDanmaku;'),
      );
    });

    test('PlDanmakuController 不再构造期快照合并开关', () {
      expect(
        RegExp(r'final bool _mergeDanmaku;').hasMatch(danmakuSrc),
        isFalse,
      );
      expect(
        danmakuSrc,
        isNot(contains(': _mergeDanmaku = _plPlayerController.mergeDanmaku')),
      );
      expect(
        danmakuSrc,
        contains('bool get _mergeDanmaku => _plPlayerController.mergeDanmaku;'),
      );
    });

    test('showArgueMsg 改为 getter，不再 late final 缓存', () {
      expect(
        RegExp(r'late final\s+showArgueMsg\s*=').hasMatch(ugcCtrlSrc),
        isFalse,
      );
      expect(
        ugcCtrlSrc,
        contains('bool get showArgueMsg => Pref.showArgueMsg;'),
      );
    });

    test('ugc 简介订阅 showArgueMsg 箱变更并在 dispose 取消', () {
      expect(
        ugcViewSrc.contains('.watch(key: SettingBoxKey.showArgueMsg)'),
        isTrue,
      );
      expect(ugcViewSrc, contains('_argueMsgSub?.cancel()'));
      expect(ugcViewSrc, contains('if (mounted) setState(() {});'));
    });

    test('阴性对照：旧式缓存片段能命中缓存正则，当前源码不命中', () {
      final cachedRe = RegExp(
        r'late final\s+[^;\n]*\b(enableTapDm|mergeDanmaku)\s*=',
      );
      expect(
        cachedRe.hasMatch(
          'late final enableTapDm = PlatformUtils.isMobile && Pref.enableTapDm;',
        ),
        isTrue,
      );
      expect(
        cachedRe.hasMatch('late final mergeDanmaku = Pref.mergeDanmaku;'),
        isTrue,
      );
    });
  });

  group('行为：改 setting 箱后内存中控制器即时读到新值', () {
    late Directory tempDir;
    late Box<dynamic> setting;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('piliplus-pref-getter-');
      Hive.init(tempDir.path);
      GStorage.regAdapter();
      setting = await Hive.openBox<dynamic>('setting');
      GStorage.setting = setting;
      GStorage.video = await Hive.openBox<dynamic>('video');
      GStorage.localCache = await Hive.openBox<dynamic>('localCache');
      GStorage.userInfo = await Hive.openBox('userInfo');
      GStorage.watchProgress = await Hive.openBox<int>('watchProgress');
      GStorage.historyWord = await Hive.openBox<dynamic>('historyWord');
    });

    setUp(() => setting.clear());

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('showDynActionBar getter 随 setting 箱变化', () async {
      final controller = _ProbeDynController();
      expect(controller.showDynActionBar, isTrue);
      await setting.put(SettingBoxKey.showDynActionBar, false);
      expect(controller.showDynActionBar, isFalse);
      await setting.put(SettingBoxKey.showDynActionBar, true);
      expect(controller.showDynActionBar, isTrue);
    });

    test('showArgueMsg getter 随 setting 箱变化', () async {
      final controller = UgcIntroController();
      expect(controller.showArgueMsg, isTrue);
      await setting.put(SettingBoxKey.showArgueMsg, false);
      expect(controller.showArgueMsg, isFalse);
      await setting.put(SettingBoxKey.showArgueMsg, true);
      expect(controller.showArgueMsg, isTrue);
    });

    test('PlPlayerController.mergeDanmaku getter 随 setting 箱变化', () async {
      final player = PlPlayerController.getInstance();
      expect(player.mergeDanmaku, isFalse);
      await setting.put(SettingBoxKey.mergeDanmaku, true);
      expect(player.mergeDanmaku, isTrue);
      await setting.put(SettingBoxKey.mergeDanmaku, false);
      expect(player.mergeDanmaku, isFalse);
    });
  });
}
