import 'dart:typed_data';

import 'package:PiliPlus/pages/dafeiyu_filter/view.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });

  setUp(() => GStorage.setting.clear());
  tearDownAll(Hive.close);

  test('comment filtering is opt-in', () {
    expect(Pref.dafeiyuEnabled, isFalse);
    expect(Pref.dafeiyuPromoEnabled, isFalse);
    expect(Pref.dafeiyuShowAvatar, isFalse);
  });

  testWidgets('threshold is saved only when the dialog is confirmed', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: DafeiyuFilterPage()));
    await tester.tap(find.text('识别阈值'));
    await tester.pumpAndSettle();
    expect(find.byType(SliderDialog), findsOneWidget);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(70);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(Pref.dafeiyuThreshold, 60);

    await tester.tap(find.text('识别阈值'));
    await tester.pumpAndSettle();
    tester.widget<Slider>(find.byType(Slider)).onChanged!(70);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(Pref.dafeiyuThreshold, 70);
    expect(find.text('70 分'), findsOneWidget);
  });

  testWidgets('UID dialog rejects empty input', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DafeiyuFilterPage()));
    await tester.tap(find.text('白名单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('请输入有效的 UID'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('添加白名单 UID'), findsNothing);
    expect(Pref.dafeiyuWhitelist, isEmpty);
  });

  testWidgets('folded comment reveals the original row on tap', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReplyFilterPlaceholder(
            message: '疑似 AI 机器人评论已折叠',
            detail: '75 分',
            child: Text('原评论'),
          ),
        ),
      ),
    );
    expect(find.text('原评论'), findsNothing);
    await tester.tap(find.text('展开评论'));
    await tester.pump();
    expect(find.text('原评论'), findsOneWidget);
  });
}
