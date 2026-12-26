import 'dart:ui' as ui;

import 'package:PiliPlus/pages/live_room/widgets/like_button.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _testPrimary = Color(0xFF4DB782);
const _mobileDelay = Duration(milliseconds: 200);
const _desktopDelay = Duration(milliseconds: 255);

ThemeData get _testTheme => ThemeData(
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: _testPrimary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: _testPrimary,
        onSurfaceVariant: const Color(0xFFCCCCCC),
      ),
);

void main() {
  late int likeTapCount;
  late int likeLongPressCount;
  late int pressStartCount;
  late int gestureCancelCount;
  late int notLoginCount;
  late int hapticCount;

  setUp(() {
    likeTapCount = 0;
    likeLongPressCount = 0;
    pressStartCount = 0;
    gestureCancelCount = 0;
    notLoginCount = 0;
    hapticCount = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate' &&
              call.arguments == 'HapticFeedbackType.lightImpact') {
            hapticCount++;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pumpButton(
    WidgetTester tester, {
    bool isLoggedIn = true,
    Duration? pressDelay,
    bool useDefaultDelay = true,
    ThemeData? theme,
    Key? boundaryKey,
  }) async {
    Widget button = LiveLikeButton(
      isLoggedIn: isLoggedIn,
      pressDelay: useDefaultDelay ? null : pressDelay,
      onNotLogin: () => notLoginCount++,
      onLikePressStart: () => pressStartCount++,
      onLikeTap: () => likeTapCount++,
      onLikeGestureCancel: () => gestureCancelCount++,
      onLikeLongPress: () => likeLongPressCount++,
    );
    if (boundaryKey != null) {
      button = RepaintBoundary(key: boundaryKey, child: button);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? _testTheme,
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(child: button),
        ),
      ),
    );
  }

  LiveLikeButtonState buttonState(WidgetTester tester) {
    return tester.state<LiveLikeButtonState>(find.byType(LiveLikeButton));
  }

  Future<void> finishDelay(WidgetTester tester, Duration delay) async {
    await tester.pump(delay);
    await tester.pump();
  }

  testWidgets(
    'waits 200ms on mobile, eases counterclockwise, then clears before one callback',
    (tester) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(LiveLikeButton)),
      );
      await tester.pump();

      expect(buttonState(tester).ringProgress, 0);
      expect(pressStartCount, 1);
      expect(hapticCount, 0);

      await tester.pump(const Duration(milliseconds: 199));
      expect(buttonState(tester).ringProgress, 0);
      expect(hapticCount, 0);
      expect(likeLongPressCount, 0);

      await tester.pump(const Duration(milliseconds: 1));
      expect(hapticCount, 1);
      expect(likeLongPressCount, 0);
      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.25), 0.001),
      );
      expect(likeLongPressCount, 0);

      await tester.pump(const Duration(milliseconds: 300));
      expect(buttonState(tester).ringProgress, closeTo(0.5, 0.001));
      expect(likeLongPressCount, 0);

      await tester.pump(const Duration(milliseconds: 300));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.75), 0.001),
      );
      expect(likeLongPressCount, 0);

      await tester.pump(const Duration(milliseconds: 299));
      expect(buttonState(tester).ringProgress, lessThan(1));
      expect(likeLongPressCount, 0);

      await tester.pump(const Duration(milliseconds: 2));
      expect(buttonState(tester).ringProgress, 0);
      expect(likeLongPressCount, 1);
      expect(likeTapCount, 0);
      expect(gestureCancelCount, 0);
      expect(hapticCount, 1);

      await tester.pump(const Duration(seconds: 2));
      expect(buttonState(tester).ringProgress, 0);
      expect(likeLongPressCount, 1);

      await gesture.up();
      await tester.pump();
      expect(buttonState(tester).ringProgress, 0);
      expect(likeTapCount, 0);
      expect(likeLongPressCount, 1);
      expect(gestureCancelCount, 0);
    },
  );

  testWidgets(
    'submits again on another completed press without checking state',
    (
      tester,
    ) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final center = tester.getCenter(find.byType(LiveLikeButton));

      final first = await tester.startGesture(center);
      await tester.pump();
      await finishDelay(tester, _mobileDelay);
      await tester.pump(const Duration(milliseconds: 1201));
      expect(likeLongPressCount, 1);
      expect(hapticCount, 1);
      await first.up();
      await tester.pump();

      final second = await tester.startGesture(center);
      await tester.pump();
      await finishDelay(tester, _mobileDelay);
      await tester.pump(const Duration(milliseconds: 1201));
      expect(likeLongPressCount, 2);
      expect(hapticCount, 2);
      expect(likeTapCount, 0);
      expect(gestureCancelCount, 0);
      expect(buttonState(tester).ringProgress, 0);
      await second.up();
      await tester.pump();
    },
  );

  testWidgets('uses the platform default delay before starting the ring', (
    tester,
  ) async {
    final delay = PlatformUtils.isMobile ? _mobileDelay : _desktopDelay;
    await pumpButton(tester);
    final center = tester.getCenter(find.byType(LiveLikeButton));

    final gesture = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(delay - const Duration(milliseconds: 1));
    expect(buttonState(tester).ringProgress, 0);
    expect(hapticCount, 0);

    await tester.pump(const Duration(milliseconds: 1));
    expect(hapticCount, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      buttonState(tester).ringProgress,
      closeTo(Curves.easeInOut.transform(0.25), 0.001),
    );
    await gesture.up();
    await tester.pump();
  });

  for (final milliseconds in [200, 255]) {
    testWidgets(
      'keeps $milliseconds ms as the tap boundary and cancels at the timer',
      (tester) async {
        final delay = Duration(milliseconds: milliseconds);
        await pumpButton(
          tester,
          useDefaultDelay: false,
          pressDelay: delay,
        );
        final center = tester.getCenter(find.byType(LiveLikeButton));

        final quick = await tester.startGesture(center);
        await tester.pump();
        await tester.pump(delay - const Duration(milliseconds: 1));
        await quick.up();
        await tester.pump();
        expect(likeTapCount, 1);
        expect(gestureCancelCount, 0);
        expect(likeLongPressCount, 0);
        expect(hapticCount, 0);
        expect(buttonState(tester).ringProgress, 0);

        final held = await tester.startGesture(center);
        await tester.pump();
        await tester.pump(delay - const Duration(milliseconds: 1));
        expect(hapticCount, 0);
        await tester.pump(const Duration(milliseconds: 1));
        expect(hapticCount, 1);
        await held.up();
        await tester.pump();
        expect(likeTapCount, 1);
        expect(gestureCancelCount, 1);
        expect(likeLongPressCount, 0);
        await tester.pump(const Duration(milliseconds: 500));
        expect(likeLongPressCount, 0);
        expect(buttonState(tester).ringProgress, 0);
      },
    );
  }

  testWidgets(
    'cancels forward animation and retracts using video reverse timing',
    (
      tester,
    ) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(LiveLikeButton)),
      );
      await tester.pump();
      await finishDelay(tester, _mobileDelay);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.25), 0.001),
      );

      await gesture.up();
      await tester.pump();
      expect(likeTapCount, 0);
      expect(likeLongPressCount, 0);
      expect(gestureCancelCount, 1);
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.25), 0.001),
      );

      await tester.pump(const Duration(milliseconds: 50));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.125), 0.001),
      );
      expect(likeLongPressCount, 0);

      await tester.pump(const Duration(milliseconds: 51));
      expect(buttonState(tester).ringProgress, 0);
      expect(likeTapCount, 0);
      expect(likeLongPressCount, 0);
    },
  );

  testWidgets(
    'a new press during retraction resumes forward from current value',
    (
      tester,
    ) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final center = tester.getCenter(find.byType(LiveLikeButton));

      final first = await tester.startGesture(center);
      await tester.pump();
      await finishDelay(tester, _mobileDelay);
      await tester.pump(const Duration(milliseconds: 720));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.6), 0.001),
      );

      await first.up();
      await tester.pump();
      expect(gestureCancelCount, 1);

      final second = await tester.startGesture(center);
      await tester.pump();
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.6), 0.001),
      );
      expect(pressStartCount, 2);

      await tester.pump(_mobileDelay - const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
      expect(hapticCount, 2);
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.1), 0.01),
      );
      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.35), 0.01),
      );
      expect(likeLongPressCount, 0);

      await tester.pump(const Duration(milliseconds: 800));
      expect(buttonState(tester).ringProgress, 0);
      expect(likeLongPressCount, 1);
      expect(likeTapCount, 0);
      await second.up();
      await tester.pump();
    },
  );

  testWidgets(
    'keeps a quick tap as one ordinary like without starting a ring',
    (
      tester,
    ) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(LiveLikeButton)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(buttonState(tester).ringProgress, 0);

      await gesture.up();
      await tester.pump();
      expect(likeTapCount, 1);
      expect(gestureCancelCount, 0);
      expect(likeLongPressCount, 0);
      expect(hapticCount, 0);
      expect(buttonState(tester).ringProgress, 0);

      await tester.pump(const Duration(milliseconds: 300));
      expect(hapticCount, 0);
      expect(buttonState(tester).ringProgress, 0);
    },
  );

  testWidgets(
    'keeps rapid taps as ordinary taps without haptic or long press',
    (
      tester,
    ) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final center = tester.getCenter(find.byType(LiveLikeButton));

      for (var i = 0; i < 4; i++) {
        final gesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 80));
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 80));
      }

      expect(likeTapCount, 4);
      expect(likeLongPressCount, 0);
      expect(pressStartCount, 4);
      expect(gestureCancelCount, 0);
      expect(hapticCount, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(buttonState(tester).ringProgress, 0);
    },
  );

  testWidgets('pointer cancellation before the timer does not add a like', (
    tester,
  ) async {
    await pumpButton(tester, useDefaultDelay: false, pressDelay: _mobileDelay);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    await gesture.cancel();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);
    expect(gestureCancelCount, 1);
    expect(hapticCount, 0);
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets(
    'pointer cancellation after animation starts reverses without calls',
    (
      tester,
    ) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(LiveLikeButton)),
      );
      await tester.pump();
      await finishDelay(tester, _mobileDelay);
      await tester.pump(const Duration(milliseconds: 300));

      await gesture.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      await tester.pump(const Duration(seconds: 2));

      expect(likeTapCount, 0);
      expect(likeLongPressCount, 0);
      expect(gestureCancelCount, 1);
      expect(hapticCount, 1);
      expect(buttonState(tester).ringProgress, 0);
    },
  );

  testWidgets('cancel after completion clears the press without another call', (
    tester,
  ) async {
    await pumpButton(tester, useDefaultDelay: false, pressDelay: _mobileDelay);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await finishDelay(tester, _mobileDelay);
    await tester.pump(const Duration(milliseconds: 1201));
    expect(likeLongPressCount, 1);
    expect(buttonState(tester).ringProgress, 0);

    buttonState(tester).cancelInteraction();
    await tester.pump();
    expect(buttonState(tester).ringProgress, 0);
    expect(gestureCancelCount, 0);

    await gesture.up();
    await tester.pump(const Duration(seconds: 2));
    expect(likeLongPressCount, 1);
    expect(likeTapCount, 0);
    expect(gestureCancelCount, 0);
  });

  testWidgets('does not start a delay, haptic, or ring while logged out', (
    tester,
  ) async {
    await pumpButton(
      tester,
      isLoggedIn: false,
      useDefaultDelay: false,
      pressDelay: _mobileDelay,
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(buttonState(tester).ringProgress, 0);
    expect(hapticCount, 0);
    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);
    expect(pressStartCount, 0);

    await gesture.up();
    await tester.pump();
    expect(notLoginCount, 1);
  });

  testWidgets('pausing the app cancels a pending press without reporting', (
    tester,
  ) async {
    await pumpButton(tester, useDefaultDelay: false, pressDelay: _mobileDelay);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await finishDelay(tester, _mobileDelay);
    await tester.pump(const Duration(milliseconds: 300));
    expect(buttonState(tester).ringProgress, greaterThan(0));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(gestureCancelCount, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));
    await gesture.up();
    await tester.pump();

    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);
    expect(gestureCancelCount, 1);
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets(
    'cancelling a pending timer through route leave does not report',
    (
      tester,
    ) async {
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(LiveLikeButton)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      buttonState(tester).cancelInteraction();
      await tester.pump(const Duration(seconds: 2));
      await gesture.up();
      await tester.pump();

      expect(likeTapCount, 0);
      expect(likeLongPressCount, 0);
      expect(gestureCancelCount, 1);
      expect(hapticCount, 0);
      expect(buttonState(tester).ringProgress, 0);
    },
  );

  testWidgets('disposing the button cancels a pending press', (tester) async {
    await pumpButton(tester, useDefaultDelay: false, pressDelay: _mobileDelay);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await finishDelay(tester, _mobileDelay);
    await tester.pump(const Duration(milliseconds: 200));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
    await gesture.up();
    await tester.pump();

    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);
  });

  testWidgets(
    'draws the video TripleWidget counterclockwise with the theme color',
    (tester) async {
      final boundaryKey = GlobalKey();
      await pumpButton(
        tester,
        useDefaultDelay: false,
        pressDelay: _mobileDelay,
        boundaryKey: boundaryKey,
      );

      expect(
        tester.getSize(find.byType(LiveLikeButton)),
        const Size.square(28),
      );
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(LiveLikeButton),
          matching: find.byType(Icon),
        ),
      );
      expect(icon.size, 22);
      final ring = tester.widget<TripleWidget>(find.byType(TripleWidget));
      expect(ring.size, 28);
      expect(ring.color, _testPrimary);
      expect(ring.strokeWidth, 1.6);

      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      Future<ByteData> capture() async {
        late ByteData data;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          image.dispose();
        });
        return data;
      }

      Color pixel(ByteData data, int x, int y) {
        final offset = (y * 28 + x) * 4;
        return Color.fromARGB(
          data.getUint8(offset + 3),
          data.getUint8(offset),
          data.getUint8(offset + 1),
          data.getUint8(offset + 2),
        );
      }

      Map<String, int> ringCounts(ByteData data) {
        final counts = {
          'topRight': 0,
          'topLeft': 0,
          'bottomRight': 0,
          'bottomLeft': 0,
        };
        for (var y = 0; y < 28; y++) {
          for (var x = 0; x < 28; x++) {
            final color = pixel(data, x, y);
            final isThemeRing =
                color.a > 0 &&
                color.g > color.r + 0.03 &&
                color.g > color.b + 0.03;
            if (!isThemeRing) {
              continue;
            }
            final vertical = y <= 12
                ? 'top'
                : y >= 15
                ? 'bottom'
                : null;
            final horizontal = x <= 12
                ? 'Left'
                : x >= 15
                ? 'Right'
                : null;
            if (vertical == null || horizontal == null) {
              continue;
            }
            final quadrant = '$vertical$horizontal';
            counts[quadrant] = counts[quadrant]! + 1;
          }
        }
        return counts;
      }

      final idle = ringCounts(await capture());
      expect(idle.values.every((count) => count == 0), isTrue);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(LiveLikeButton)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 199));
      final waiting = ringCounts(await capture());
      expect(waiting.values.every((count) => count == 0), isTrue);

      await finishDelay(tester, const Duration(milliseconds: 1));
      final started = ringCounts(await capture());
      expect(started.values.every((count) => count == 0), isTrue);

      await tester.pump(const Duration(milliseconds: 300));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.25), 0.001),
      );
      final quarter = ringCounts(await capture());
      expect(quarter['topLeft'], greaterThan(0));
      expect(quarter['topRight'], 0);
      expect(quarter['bottomRight'], 0);
      expect(quarter['bottomLeft'], 0);

      await tester.pump(const Duration(milliseconds: 300));
      expect(buttonState(tester).ringProgress, closeTo(0.5, 0.001));
      final half = ringCounts(await capture());
      expect(half['topLeft'], greaterThan(0));
      expect(half['bottomLeft'], greaterThan(0));
      expect(half['topRight'], 0);
      expect(half['bottomRight'], 0);

      await tester.pump(const Duration(milliseconds: 120));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.6), 0.001),
      );
      final threeQuadrants = ringCounts(await capture());
      expect(threeQuadrants['topLeft'], greaterThan(0));
      expect(threeQuadrants['bottomLeft'], greaterThan(0));
      expect(threeQuadrants['bottomRight'], greaterThan(0));
      expect(threeQuadrants['topRight'], 0);

      await tester.pump(const Duration(milliseconds: 360));
      expect(
        buttonState(tester).ringProgress,
        closeTo(Curves.easeInOut.transform(0.9), 0.001),
      );
      final almostAll = ringCounts(await capture());
      expect(almostAll.values.every((count) => count > 0), isTrue);

      await tester.pump(const Duration(milliseconds: 121));
      expect(buttonState(tester).ringProgress, 0);
      expect(likeLongPressCount, 1);
      final cleared = ringCounts(await capture());
      expect(cleared.values.every((count) => count == 0), isTrue);

      await gesture.up();
      await tester.pump();
    },
  );
}
