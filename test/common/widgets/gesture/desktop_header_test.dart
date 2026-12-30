import 'package:PiliPlus/plugin/pl_player/widgets/desktop_header.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
