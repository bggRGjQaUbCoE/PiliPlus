import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('tabbar height', (tester) async {
    const dividerHeight = 2.0;

    Future<void> pumpWidget(double height) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Center(
              child: DefaultTabController(
                length: 1,
                child: TabBar(
                  dividerHeight: dividerHeight,
                  tabs: [Tab(height: height, text: 'tab')],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final height in const <double>[40, 42, 45, 48, 50]) {
      await pumpWidget(height - dividerHeight);
      expect(tester.getSize(find.byType(TabBar)).height, height);
    }
  });
}
