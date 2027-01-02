import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/text_field.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/player_keyboard_focus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _channel = MethodChannel('piliplus/player_keyboard');

void main() {
  testWidgets(
    'restores IME on startup and retries a failed restore on disposal',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      var imeDetached = true;
      Object? nextError;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        final error = nextError;
        nextError = null;
        if (error != null) throw error;
        imeDetached = call.arguments as bool;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

      await PlayerKeyboardFocus.restoreWindowsIme();
      expect(imeDetached, isFalse);

      final outside = FocusNode();
      final player = FocusNode();
      addTearDown(outside.dispose);
      addTearDown(player.dispose);
      var shortcuts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              Focus(focusNode: outside, child: const SizedBox.shrink()),
              PlayerKeyboardFocus(
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent && event.logicalKey == .keyS) {
                    shortcuts++;
                    return .handled;
                  }
                  return .ignored;
                },
                child: Focus(focusNode: player, child: const SizedBox.shrink()),
              ),
            ],
          ),
        ),
      );
      outside.requestFocus();
      await tester.pump();
      expect(imeDetached, isFalse);

      nextError = MissingPluginException();
      player.requestFocus();
      await tester.pump();
      expect(imeDetached, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      expect(shortcuts, 1);

      player.parent!.requestFocus();
      await tester.pump();
      expect(imeDetached, isTrue);

      nextError = PlatformException(code: 'ime-context');
      outside.requestFocus();
      await tester.pump();
      expect(imeDetached, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(imeDetached, isFalse);
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    'restores IME for both editors and follows focus into a shortcut dialog',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final requests = <bool>[];
      messenger.setMockMethodCallHandler(_channel, (call) async {
        requests.add(call.arguments as bool);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

      final player = FocusNode();
      final text = FocusNode();
      final richText = FocusNode();
      final richController = RichTextEditingController();
      addTearDown(player.dispose);
      addTearDown(text.dispose);
      addTearDown(richText.dispose);
      addTearDown(richController.dispose);

      var shortcuts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlayerKeyboardFocus(
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent && event.logicalKey == .keyS) {
                  shortcuts++;
                  return .handled;
                }
                return .ignored;
              },
              child: Column(
                children: [
                  Focus(focusNode: player, child: const SizedBox.shrink()),
                  TextField(focusNode: text),
                  RichTextField(
                    controller: richController,
                    focusNode: richText,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      for (final editor in [text, richText]) {
        editor.requestFocus();
        await tester.pump();
        expect(requests.last, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
        expect(shortcuts, 0);
        player.requestFocus();
        await tester.pump();
        expect(requests.last, isTrue);
      }

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      showDialog<void>(
        context: tester.element(find.byType(PlayerKeyboardFocus)),
        requestFocus: true,
        builder: (context) => PlayerKeyboardFocus(
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent && event.logicalKey == .keyS) {
              Navigator.of(context).pop();
              return .handled;
            }
            return .ignored;
          },
          child: const SizedBox.shrink(),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests.last, isTrue);
      expect(navigator.canPop(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(navigator.canPop(), isFalse);
      expect(requests.last, isTrue);
      expect(shortcuts, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(requests.last, isFalse);
    },
    skip: !Platform.isWindows,
  );
}
