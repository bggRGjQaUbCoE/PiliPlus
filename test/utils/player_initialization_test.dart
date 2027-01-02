import 'dart:io';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

class _FakeWakelockPlatform extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}

  @override
  Future<bool> get enabled async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    wakelockPlusPlatformInstance = _FakeWakelockPlatform();
    dir = await Directory.systemTemp.createTemp('piliplus-player-test-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test(
    'overlay can check completion and handle taps before player creation',
    () async {
      final controller = PlPlayerController.getInstance();
      expect(controller.videoPlayerController, isNull);
      expect(controller.isCompleted, isFalse);
      await controller.onDoubleTapCenter();
      controller.dispose();
    },
  );

  test(
    'late dispose of a stale controller does not replace the active one',
    () {
      final stale = PlPlayerController.getInstance()..dispose();

      final active = PlPlayerController.getInstance();
      stale.dispose();
      expect(
        identical(PlPlayerController.getInstance(), active),
        isTrue,
      );

      // Tear down the active singleton (two references were acquired above).
      active
        ..dispose()
        ..dispose();
    },
  );
}
