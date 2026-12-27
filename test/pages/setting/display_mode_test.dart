import 'package:PiliPlus/pages/setting/pages/display_mode.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  testWidgets('reading the current mode never requests or writes a mode', (
    tester,
  ) async {
    const channel = MethodChannel('flutter_display_mode');
    const current = {
      'id': 1,
      'width': 1080,
      'height': 2400,
      'refreshRate': 60.0,
    };
    const preferred = {
      'id': 2,
      'width': 1080,
      'height': 2400,
      'refreshRate': 120.0,
    };
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'getSupportedModes' => [current, preferred],
          'getPreferredMode' => preferred,
          'getActiveMode' => current,
          _ => throw PlatformException(code: 'unexpected-write'),
        };
      });
    const events = MethodChannel('piliplus/display-mode');
    final subscriptions = <String>[];
    messenger.setMockMethodCallHandler(events, (call) async {
      subscriptions.add(call.method);
      return null;
    });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(channel, null)
        ..setMockMethodCallHandler(events, null);
    });
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: [Locale('zh', 'CN')],
        home: SetDisplayMode(),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, ['getSupportedModes', 'getPreferredMode', 'getActiveMode']);
    expect(find.textContaining('当前：60 Hz'), findsOneWidget);
    expect(find.textContaining('当前生效'), findsOneWidget);
    expect(find.text('120 Hz'), findsOneWidget);
    await messenger.handlePlatformMessage(
      events.name,
      events.codec.encodeSuccessEnvelope(preferred),
      null,
    );
    await tester.pump();
    expect(find.textContaining('当前：120 Hz'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(subscriptions, ['listen', 'cancel']);
  });
}
