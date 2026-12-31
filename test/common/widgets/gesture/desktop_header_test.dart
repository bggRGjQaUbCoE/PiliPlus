import 'package:PiliPlus/plugin/pl_player/widgets/desktop_header.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kTouchSlop, kPrecisePointerHitSlop;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('desktop header', (tester) async {
    bool dragWindow = false;
    bool tap = false;
    bool drag = false;

    void reset() {
      dragWindow = false;
      tap = false;
      drag = false;
    }

    Future<void> pumpWidget(double headerHeight) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: DesktopHeader(
              headerHeight: headerHeight,
              onPanStart: () {
                dragWindow = true;
              },
              child: GestureDetector(
                behavior: .opaque,
                onTap: () {
                  tap = true;
                },
                onVerticalDragStart: (details) {
                  drag = true;
                },
                onHorizontalDragStart: (details) {
                  drag = true;
                },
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
      required Offset offset,
    }) async {
      reset();
      await tester.runAsync(() async {
        await tester.dragFrom(
          startLocation,
          offset,
          touchSlopX: kDragSlopDefault,
          touchSlopY: kDragSlopDefault,
          kind: kind,
        );
      });
    }

    Future<void> onTap(
      Offset location, {
      PointerDeviceKind kind = .mouse,
    }) async {
      reset();
      await tester.runAsync(() async {
        await tester.tapAt(location, kind: kind);
      });
    }

    await pumpWidget(kToolbarHeight);

    const offsetV = Offset(0, kTouchSlop);
    const offsetH = Offset(kTouchSlop, 0);
    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight / 2),
      offset: offsetV,
    );
    expect(dragWindow, true);
    expect(tap, false);
    expect(drag, false);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight / 2),
      offset: offsetH,
    );
    expect(dragWindow, true);
    expect(tap, false);
    expect(drag, false);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight),
      offset: offsetV,
    );
    expect(dragWindow, false);
    expect(tap, false);
    expect(drag, true);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight),
      offset: offsetH,
    );
    expect(dragWindow, false);
    expect(tap, false);
    expect(drag, true);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight * 2),
      offset: offsetV,
    );
    expect(dragWindow, false);
    expect(tap, false);
    expect(drag, true);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight * 2),
      offset: offsetH,
    );
    expect(dragWindow, false);
    expect(tap, false);
    expect(drag, true);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight / 2),
      offset: .zero,
    );
    expect(dragWindow, false);
    expect(tap, true);
    expect(drag, false);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight / 2),
      offset: const Offset(0, kPrecisePointerHitSlop),
    );
    expect(dragWindow, false);
    expect(tap, true);
    expect(drag, false);

    await onDrag(
      const Offset(kToolbarHeight, kToolbarHeight / 2),
      offset: const Offset(kPrecisePointerHitSlop, 0),
    );
    expect(dragWindow, false);
    expect(tap, true);
    expect(drag, false);

    await onTap(const Offset(kToolbarHeight, kToolbarHeight / 2));
    expect(dragWindow, false);
    expect(tap, true);
    expect(drag, false);
  });
}
