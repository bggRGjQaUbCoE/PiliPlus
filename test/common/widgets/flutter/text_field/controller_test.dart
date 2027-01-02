import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const host = Key('editor');

  String markedText(
    WidgetTester tester,
    RichTextEditingController controller, {
    bool withComposing = true,
  }) {
    final span = controller.buildTextSpan(
      context: tester.element(find.byKey(host)),
      withComposing: withComposing,
    );
    expect(span.toPlainText(), controller.text);
    final marked = StringBuffer();
    span.visitChildren((child) {
      if (child is TextSpan &&
          child.style?.decoration == TextDecoration.underline) {
        marked.write(child.text);
      }
      return true;
    });
    return marked.toString();
  }

  testWidgets(
    'only the active syllable is marked after consecutive insertions',
    (
      tester,
    ) async {
      await tester.pumpWidget(const SizedBox(key: host));
      final controller = RichTextEditingController();
      addTearDown(controller.dispose);

      void insert(String syllable) {
        final offset = controller.text.length;
        final delta = TextEditingDeltaInsertion(
          oldText: controller.text,
          textInserted: syllable,
          insertionOffset: offset,
          selection: TextSelection.collapsed(offset: offset + 1),
          composing: TextRange(start: offset, end: offset + 1),
        );
        controller.syncRichText(delta);
        controller.value = delta.apply(controller.value);
      }

      insert('가');
      expect(markedText(tester, controller), '가');
      insert('나');
      expect(controller.plainText, '가나');
      expect(markedText(tester, controller), '나');
      expect(markedText(tester, controller, withComposing: false), isEmpty);
      expect(markedText(tester, controller), '나');
      controller.clearComposing();
      expect(markedText(tester, controller), isEmpty);
    },
  );

  testWidgets(
    'a range-only update can mark existing text across item boundaries',
    (
      tester,
    ) async {
      await tester.pumpWidget(const SizedBox(key: host));
      final controller = RichTextEditingController(
        items: [
          RichTextItem.fromStart('😀か'),
          RichTextItem(text: 'な!', range: const TextRange(start: 3, end: 5)),
        ],
      );
      addTearDown(controller.dispose);
      final delta = TextEditingDeltaNonTextUpdate(
        oldText: controller.text,
        selection: const TextSelection.collapsed(offset: 4),
        composing: const TextRange(start: 2, end: 4),
      );
      controller.syncRichText(delta);
      controller.value = delta.apply(controller.value);
      expect(markedText(tester, controller), 'かな');
      expect(controller.plainText, '😀かな!');
    },
  );

  testWidgets('a partial composing range keeps an adjacent emote', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox(key: host));
    final controller = RichTextEditingController(
      items: [
        RichTextItem.fromStart(
          '\uFFFC',
          type: RichTextType.emoji,
          rawText: '[emote]',
          emote: Emote(url: '', width: 22),
        ),
        RichTextItem(text: '你好', range: const TextRange(start: 1, end: 3)),
      ],
    );
    addTearDown(controller.dispose);
    controller.value = controller.value.copyWith(
      selection: const TextSelection.collapsed(offset: 3),
      composing: const TextRange(start: 2, end: 3),
    );
    final span = controller.buildTextSpan(
      context: tester.element(find.byKey(host)),
      withComposing: true,
    );
    expect(span.children!.first, isA<WidgetSpan>());
    expect(markedText(tester, controller), '好');
    expect(controller.rawText, '[emote]你好');
  });
}
