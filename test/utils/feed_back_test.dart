import 'package:PiliPlus/utils/feed_back.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platformCalls = <MethodCall>[];
  setUp(() {
    platformCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    enableFeedback = false;
  });

  test('all haptic helpers are gated by enableFeedback', () {
    enableFeedback = false;
    feedBack();
    lightImpact();
    mediumImpact();
    heavyImpact();
    vibrate();
    selectionClick();
    expect(platformCalls, isEmpty);
  });

  test('enabled haptic helpers dispatch the matching impact', () {
    enableFeedback = true;
    feedBack();
    mediumImpact();
    heavyImpact();
    vibrate();
    selectionClick();
    expect(platformCalls.map((e) => e.method), everyElement('HapticFeedback.vibrate'));
    expect(
      platformCalls.map((e) => e.arguments),
      [
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.heavyImpact',
        null,
        'HapticFeedbackType.selectionClick',
      ],
    );
  });
}
