import 'package:PiliPlus/plugin/pl_player/widgets/app_bar_ani.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('paused controls yield to the collapsed video toolbar', (
    tester,
  ) async {
    const top = ValueKey('header');
    const bottom = ValueKey('footer');
    Future<void> resize(double height) async {
      await tester.pumpWidget(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 380,
            height: height,
            child: const PlayerControlBars(
              top: SizedBox(key: top, height: 56),
              bottom: SizedBox(key: bottom, height: 78),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }

    await resize(216);
    final header = tester.element(find.byKey(top));
    expect(tester.getBottomLeft(find.byKey(bottom)).dy, 216);
    for (final height in [124.0, 112.0, 56.0, 112.0]) {
      await resize(height);
      expect(tester.getBottomLeft(find.byKey(top)).dy, lessThanOrEqualTo(0));
      expect(
        tester.getTopLeft(find.byKey(bottom)).dy,
        greaterThanOrEqualTo(height),
      );
    }
    await resize(134);
    expect(tester.element(find.byKey(top)), same(header));
    expect(tester.getTopLeft(find.byKey(top)).dy, 0);
    expect(tester.getTopLeft(find.byKey(bottom)).dy, 56);
  });
}
