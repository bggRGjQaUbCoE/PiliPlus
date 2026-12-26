import 'package:PiliPlus/pages/setting/widgets/dual_slider_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'both sliders update the preview and cancel leaves the values unsaved',
    (tester) async {
      (double, double)? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showDialog<(double, double)>(
                    context: context,
                    builder: (_) => DualSliderDialog(
                      title: const Text('Spacing'),
                      description1: const Text('Margin'),
                      description2: const Text('Gap'),
                      value1: 12,
                      value2: 8,
                      min: 0,
                      max: 24,
                      divisions: 24,
                      precise: 0,
                      preview: (margin, gap) => Text('$margin / $gap'),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('12.0 / 8.0'), findsOneWidget);
      tester.widget<Slider>(find.byType(Slider).first).onChanged!(5);
      await tester.pump();
      tester.widget<Slider>(find.byType(Slider).last).onChanged!(6);
      await tester.pumpAndSettle();
      expect(find.text('5.0 / 6.0'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(result, (12.0, 8.0));
    },
  );
}
