// ignore_for_file: deprecated_member_use

import 'dart:io' show Directory;

import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-font-weight-test-',
    );
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  testWidgets('FontWeight', (tester) async {
    Future<void> pumpWidget() async {
      final theme = ThemeUtils.getThemeData(
        colorScheme: const .light(),
        isDynamic: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeUtils.lightTheme = theme,
          darkTheme: ThemeUtils.darkTheme = theme,
          themeMode: ThemeUtils.themeMode = .light,
          home: const Material(),
        ),
      );
      await tester.pumpAndSettle();
    }

    FontWeight bold() => Theme.of(tester.element(find.byType(Material))).bold;

    FontWeight? fontWeight = .w100;
    Future<void> setFontWeight() => tester.runAsync(() async {
      await GStorage.setting.put(
        SettingBoxKey.appFontWeightV2,
        fontWeight?.index,
      );
    });

    await pumpWidget();
    expect(ThemeUtils.theme.bold, FontWeight.bold);
    expect(bold(), FontWeight.bold);

    await setFontWeight();
    await pumpWidget();
    expect(Pref.appFontWeight, fontWeight);
    expect(ThemeUtils.theme.bold, fontWeight);
    expect(bold(), fontWeight);

    fontWeight = .w400;
    await setFontWeight();
    await pumpWidget();
    expect(Pref.appFontWeight, fontWeight);
    expect(ThemeUtils.theme.bold, FontWeight.bold);
    expect(bold(), FontWeight.bold);

    fontWeight = .w900;
    await setFontWeight();
    await pumpWidget();
    expect(Pref.appFontWeight, fontWeight);
    expect(ThemeUtils.theme.bold, fontWeight);
    expect(bold(), fontWeight);

    fontWeight = null;
    await setFontWeight();
    await pumpWidget();
    expect(Pref.appFontWeight, FontWeight.normal);
    expect(ThemeUtils.theme.bold, FontWeight.bold);
    expect(bold(), FontWeight.bold);
  });
}
