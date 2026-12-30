import 'package:PiliPlus/plugin/pl_player/widgets/desktop_header.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final pip in [false, true]) {
    final name = pip ? 'PiP header' : 'hidden title bar';
    testWidgets('$name preserves mouse clicks and deliberate drags', (
      tester,
    ) async {
      var taps = 0;
      var drags = 0;
      final button = TextButton(
        onPressed: () => taps++,
        child: const Text('Action'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: DesktopHeader(
              headerHeight: pip ? double.infinity : kToolbarHeight,
              onPanStart: () => drags++,
              child: Align(
                alignment: pip ? Alignment.center : Alignment.topCenter,
                child: button,
              ),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(TextButton));
      for (final dx in [0.0, 0.5, 1.0, 2.0, 5.0]) {
        taps = drags = 0;
        final mouse = await tester.startGesture(center, kind: .mouse);
        if (dx > 0) await mouse.moveBy(Offset(dx, 0));
        await mouse.up();
        await mouse.removePointer();
        await tester.pumpAndSettle();

        final isDrag = dx == 5;
        expect(taps, isDrag ? 0 : 1, reason: 'mouse moved $dx px');
        expect(drags, isDrag ? 1 : 0, reason: 'mouse moved $dx px');
      }
    });
  }

  testWidgets('desktop header', (tester) async {
    bool drag = false;

    Future<void> pumpWidget(double headerHeight) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: DesktopHeader(
              headerHeight: headerHeight,
              onPanStart: () {
                drag = true;
              },
              child: GestureDetector(
                behavior: .opaque,
                onTap: () {},
                onLongPress: () {},
                onDoubleTap: () {},
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> onDrag(
      Offset startLocation, {
      PointerDeviceKind kind = .mouse,
    }) async {
      drag = false;
      await tester.runAsync(() async {
        await tester.dragFrom(
          startLocation,
          const Offset(0, 5),
          touchSlopX: kDragSlopDefault,
          touchSlopY: kDragSlopDefault,
          kind: kind,
        );
      });
    }

    await pumpWidget(kToolbarHeight);

    await onDrag(const Offset(kToolbarHeight, kToolbarHeight / 2));
    expect(drag, true);

    await onDrag(const Offset(kToolbarHeight, kToolbarHeight));
    expect(drag, false);

    await onDrag(const Offset(kToolbarHeight, kToolbarHeight * 2));
    expect(drag, false);
  });
}
