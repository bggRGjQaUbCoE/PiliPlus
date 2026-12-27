import 'dart:io';

import 'package:PiliPlus/utils/fish_store.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('piliplus-whitelist-');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('can add the first UID and remove the last UID', () async {
    expect(dafeiyuWhitelist(), isEmpty);
    await dafeiyuWhitelistAdd('123');
    await dafeiyuWhitelistAdd('123');
    expect(dafeiyuWhitelist(), ['123']);
    await dafeiyuWhitelistRemove('123');
    expect(dafeiyuWhitelist(), isEmpty);
  });
}
