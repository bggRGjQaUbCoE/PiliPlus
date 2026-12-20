import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:PiliPlus/pages/live_room/widgets/like_button.dart';
import 'package:PiliPlus/utils/bili_colors.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late int likeTapCount;
  late int likeLongPressCount;
  late int pressStartCount;
  late int gestureCancelCount;
  late int notLoginCount;

  setUp(() {
    likeTapCount = 0;
    likeLongPressCount = 0;
    pressStartCount = 0;
    gestureCancelCount = 0;
    notLoginCount = 0;
  });

  Future<void> pumpButton(
    WidgetTester tester, {
    bool isLoggedIn = true,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: LiveLikeButton(
              isLoggedIn: isLoggedIn,
              onNotLogin: () => notLoginCount++,
              onLikePressStart: () => pressStartCount++,
              onLikeTap: () => likeTapCount++,
              onLikeGestureCancel: () => gestureCancelCount++,
              onLikeLongPress: () => likeLongPressCount++,
            ),
          ),
        ),
      ),
    );
  }

  LiveLikeButtonState buttonState(WidgetTester tester) {
    return tester.state<LiveLikeButtonState>(find.byType(LiveLikeButton));
  }

  testWidgets('fills linearly for three seconds and triggers once', (
    tester,
  ) async {
    await pumpButton(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();

    expect(buttonState(tester).ringProgress, 0);

    await tester.pump(const Duration(milliseconds: 750));
    expect(buttonState(tester).ringProgress, closeTo(0.25, 0.001));
    expect(likeLongPressCount, 0);

    await tester.pump(const Duration(milliseconds: 750));
    expect(buttonState(tester).ringProgress, closeTo(0.5, 0.001));

    await tester.pump(const Duration(milliseconds: 750));
    expect(buttonState(tester).ringProgress, closeTo(0.75, 0.001));

    await tester.pump(const Duration(milliseconds: 749));
    expect(buttonState(tester).ringProgress, lessThan(1));
    expect(likeLongPressCount, 0);

    await tester.pump(const Duration(milliseconds: 1));
    expect(buttonState(tester).ringProgress, 1);
    expect(likeLongPressCount, 1);
    expect(likeTapCount, 0);

    await tester.pump(const Duration(seconds: 2));
    expect(buttonState(tester).ringProgress, 1);
    expect(likeLongPressCount, 1);

    await gesture.up();
    await tester.pump();
    expect(buttonState(tester).ringProgress, 0);
    expect(likeTapCount, 0);
    expect(likeLongPressCount, 1);
  });

  testWidgets('allows a new completed press after release', (tester) async {
    await pumpButton(tester);
    final center = tester.getCenter(find.byType(LiveLikeButton));

    final first = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(likeLongPressCount, 1);
    await first.up();
    await tester.pump();

    final second = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(likeLongPressCount, 2);
    expect(likeTapCount, 0);
    await second.up();
    await tester.pump();
  });

  testWidgets(
    'cancels after long-press recognition and retracts at the same speed',
    (tester) async {
      await pumpButton(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(LiveLikeButton)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(buttonState(tester).ringProgress, closeTo(0.4, 0.001));
      expect(pressStartCount, 1);

      await gesture.up();
      await tester.pump();
      expect(likeTapCount, 0);
      expect(likeLongPressCount, 0);
      expect(gestureCancelCount, 1);
      expect(buttonState(tester).ringProgress, closeTo(0.4, 0.001));

      await tester.pump(const Duration(milliseconds: 600));
      expect(buttonState(tester).ringProgress, closeTo(0.2, 0.001));
      await tester.pump(const Duration(milliseconds: 600));
      expect(buttonState(tester).ringProgress, 0);
      expect(likeTapCount, 0);
      expect(likeLongPressCount, 0);
    },
  );

  testWidgets('keeps a quick tap as one ordinary like and retracts', (
    tester,
  ) async {
    await pumpButton(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(buttonState(tester).ringProgress, closeTo(0.04, 0.001));

    await gesture.up();
    await tester.pump();
    expect(likeTapCount, 1);
    expect(likeLongPressCount, 0);
    expect(buttonState(tester).ringProgress, closeTo(0.04, 0.001));

    await tester.pump(const Duration(milliseconds: 60));
    expect(buttonState(tester).ringProgress, closeTo(0.02, 0.001));
    await tester.pump(const Duration(milliseconds: 60));
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets('keeps 500ms as the boundary between tap and held press', (
    tester,
  ) async {
    await pumpButton(tester);
    final center = tester.getCenter(find.byType(LiveLikeButton));

    final quick = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 499));
    await quick.up();
    await tester.pump();
    expect(likeTapCount, 1);
    expect(gestureCancelCount, 0);
    await tester.pump(const Duration(milliseconds: 499));

    final held = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await held.up();
    await tester.pump();
    expect(likeTapCount, 1);
    expect(gestureCancelCount, 1);
    expect(likeLongPressCount, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets('keeps rapid taps as ordinary taps without long-press calls', (
    tester,
  ) async {
    await pumpButton(tester);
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
    await tester.pump(const Duration(seconds: 1));
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets('a new press during retraction restarts from zero', (
    tester,
  ) async {
    await pumpButton(tester);
    final center = tester.getCenter(find.byType(LiveLikeButton));

    final first = await tester.startGesture(center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await first.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(buttonState(tester).ringProgress, closeTo(0.267, 0.001));

    final second = await tester.startGesture(center);
    await tester.pump();
    expect(buttonState(tester).ringProgress, 0);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(buttonState(tester).ringProgress, closeTo(0.5, 0.001));
    expect(likeLongPressCount, 0);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(likeLongPressCount, 1);
    expect(likeTapCount, 0);
    await second.up();
    await tester.pump();
  });

  testWidgets('pointer cancellation discards a pending long press', (
    tester,
  ) async {
    await pumpButton(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));

    await gesture.cancel();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);
    expect(gestureCancelCount, 1);
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets('a quick canceled tap keeps the original ordinary like', (
    tester,
  ) async {
    await pumpButton(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump(const Duration(milliseconds: 120));

    await gesture.cancel();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(likeTapCount, 1);
    expect(likeLongPressCount, 0);
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets('cancel after completion clears the ring without a second call', (
    tester,
  ) async {
    await pumpButton(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(likeLongPressCount, 1);

    buttonState(tester).cancelInteraction();
    await tester.pump();
    expect(buttonState(tester).ringProgress, 0);
    await gesture.up();
    await tester.pump(const Duration(seconds: 3));
    expect(likeLongPressCount, 1);
    expect(likeTapCount, 0);
  });

  testWidgets('does not start a ring or report while logged out', (
    tester,
  ) async {
    await pumpButton(tester, isLoggedIn: false);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(buttonState(tester).ringProgress, 0);
    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);

    await gesture.up();
    await tester.pump();
    expect(notLoginCount, 1);
  });

  testWidgets('pausing the app cancels a pending press without reporting', (
    tester,
  ) async {
    await pumpButton(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 4));
    await gesture.up();
    await tester.pump();

    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);
    expect(gestureCancelCount, 1);
    expect(buttonState(tester).ringProgress, 0);
  });

  testWidgets('disposing the button cancels a pending press', (tester) async {
    await pumpButton(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
    await gesture.up();
    await tester.pump();

    expect(likeTapCount, 0);
    expect(likeLongPressCount, 0);
  });

  testWidgets('draws a 2px pink ring clockwise from twelve oclock', (
    tester,
  ) async {
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: LiveLikeButton(
                isLoggedIn: true,
                onNotLogin: () => notLoginCount++,
                onLikePressStart: () => pressStartCount++,
                onLikeTap: () => likeTapCount++,
                onLikeGestureCancel: () => gestureCancelCount++,
                onLikeLongPress: () => likeLongPressCount++,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(LiveLikeButton)),
      const Size.square(34),
    );
    final icon = tester.widget<Icon>(
      find.descendant(
        of: find.byType(LiveLikeButton),
        matching: find.byType(Icon),
      ),
    );
    expect(icon.size, 22);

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
      final offset = (y * 34 + x) * 4;
      return Color.fromARGB(
        data.getUint8(offset + 3),
        data.getUint8(offset),
        data.getUint8(offset + 1),
        data.getUint8(offset + 2),
      );
    }

    Map<String, int> pinkQuadrants(ByteData data) {
      final counts = {
        'topRight': 0,
        'topLeft': 0,
        'bottomRight': 0,
        'bottomLeft': 0,
      };
      for (var y = 0; y < 34; y++) {
        for (var x = 0; x < 34; x++) {
          if (pixel(data, x, y) != BiliColors.pinkLight) {
            continue;
          }
          final vertical = y <= 16 ? 'top' : 'bottom';
          final horizontal = x >= 17 ? 'Right' : 'Left';
          final quadrant = '$vertical$horizontal';
          counts[quadrant] = counts[quadrant]! + 1;
        }
      }
      return counts;
    }

    expect(pixel(await capture(), 17, 1).a, 0);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiveLikeButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    final quarter = pinkQuadrants(await capture());
    expect(quarter['topRight'], greaterThan(0));
    expect(quarter['topLeft'], 0);
    expect(quarter['bottomRight'], 0);
    expect(quarter['bottomLeft'], 0);

    await tester.pump(const Duration(milliseconds: 750));
    final half = pinkQuadrants(await capture());
    expect(half['topRight'], greaterThan(0));
    expect(half['bottomRight'], greaterThan(0));
    expect(half['topLeft'], 0);
    expect(half['bottomLeft'], 0);

    await tester.pump(const Duration(milliseconds: 750));
    final threeQuarters = pinkQuadrants(await capture());
    expect(threeQuarters['topRight'], greaterThan(0));
    expect(threeQuarters['bottomRight'], greaterThan(0));
    expect(threeQuarters['bottomLeft'], greaterThan(0));
    expect(threeQuarters['topLeft'], 0);

    await tester.pump(const Duration(milliseconds: 750));
    final full = await capture();
    expect(pixel(full, 16, 1), BiliColors.pinkLight);
    expect(pixel(full, 32, 16), BiliColors.pinkLight);
    expect(pixel(full, 16, 32), BiliColors.pinkLight);
    expect(pixel(full, 1, 16), BiliColors.pinkLight);

    await gesture.up();
    await tester.pump();
  });
}
