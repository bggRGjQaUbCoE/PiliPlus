import 'dart:io';

import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show RxList;
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show Player;

class _Player extends Fake implements Player {}

class _Controller extends Fake implements PlPlayerController {
  @override
  bool isLive = false;

  @override
  Player? videoPlayerController = _Player();
}

class _Video extends Fake implements VideoDetailController {
  @override
  final subtitles = RxList<Subtitle>();
  int toggles = 0;

  @override
  Future<void> toggleSubtitle() async {
    toggles++;
  }
}

class _Intro extends Fake implements CommonIntroController {
  @override
  bool get isTripling => false;

  @override
  final _Video videoDetailCtr = _Video();
}

void main() {
  testWidgets('only plain C toggles captions once on macOS video', (
    tester,
  ) async {
    final player = _Controller();
    final intro = _Intro();
    final video = intro.videoDetailCtr;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: PlayerFocus(
            plPlayerController: player,
            introController: intro,
            onSendDanmaku: () {},
            child: const TextField(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    const c = LogicalKeyboardKey.keyC;
    await tester.sendKeyEvent(c);
    expect(video.toggles, 0);
    video.subtitles.add(Subtitle(id: 1, lan: 'zh'));
    await tester.sendKeyDownEvent(c);
    await tester.sendKeyRepeatEvent(c);
    await tester.sendKeyUpEvent(c);
    final expected = Platform.isMacOS ? 1 : 0;
    expect(video.toggles, expected);
    for (final modifier in const [
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.controlLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(c);
      await tester.sendKeyUpEvent(modifier);
    }
    player.isLive = true;
    await tester.sendKeyEvent(c);
    player.isLive = false;
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(c);
    expect(video.toggles, expected);
  });
}
