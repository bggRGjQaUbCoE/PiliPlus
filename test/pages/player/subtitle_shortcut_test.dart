import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart'
    show RichTextEditingController;
import 'package:PiliPlus/common/widgets/flutter/text_field/text_field.dart'
    show RichTextField;
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:dio/dio.dart' show InterceptorsWrapper, Response;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show RxBool, RxList;
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show Player, SubtitleTrack;

class _Player extends Fake implements Player {
  final tracks = <String>[];
  Completer<void>? pending;

  @override
  Future<void> setSubtitleTrack(
    SubtitleTrack track, {
    bool synchronized = true,
  }) async {
    tracks.add(track.id);
    await pending?.future;
  }
}

class _Detail extends VideoDetailController {
  final _player = _Controller();

  @override
  PlPlayerController get plPlayerController => _player;

  void addTracks() {
    subtitles.addAll([
      Subtitle(id: 1, lan: 'zh'),
      Subtitle(id: 2, lan: 'en'),
    ]);
    vttSubtitles[0] = (isData: true, id: 'zh');
    vttSubtitles[1] = (isData: true, id: 'en');
  }
}

class _Controller extends Fake implements PlPlayerController {
  @override
  bool isLive = false;

  @override
  bool processing = false;

  @override
  bool get enableBlock => false;
  @override
  bool get showViewPoints => false;
  @override
  bool get showDmChart => false;

  @override
  Player? videoPlayerController = _Player();
}

class _Video extends Fake implements VideoDetailController {
  @override
  final videoState = RxBool(true);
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
  testWidgets('only plain C toggles captions once on desktop video', (
    tester,
  ) async {
    final player = _Controller();
    final intro = _Intro();
    final video = intro.videoDetailCtr;
    final editor = TextEditingController(text: '字幕 copy');
    addTearDown(editor.dispose);
    final rich = RichTextEditingController();
    addTearDown(rich.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: PlayerFocus(
            plPlayerController: player,
            introController: intro,
            onSendDanmaku: () {},
            child: Column(
              children: [
                TextField(controller: editor),
                RichTextField(controller: rich),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    const c = LogicalKeyboardKey.keyC;
    await tester.sendKeyEvent(c);
    expect(video.toggles, 0);
    video.subtitles.add(Subtitle(id: 1, lan: 'zh'));
    final focus = FocusManager.instance.primaryFocus!;
    expect(
      focus.onKeyEvent!(
        focus,
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.keyC,
          logicalKey: c,
          timeStamp: Duration.zero,
          synthesized: true,
        ),
      ),
      KeyEventResult.ignored,
    );
    await tester.sendKeyDownEvent(c);
    await tester.sendKeyRepeatEvent(c);
    await tester.sendKeyUpEvent(c);
    final expected = Platform.isWindows || Platform.isMacOS ? 1 : 0;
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
    final backend = player.videoPlayerController;
    player.videoPlayerController = null;
    await tester.sendKeyEvent(c);
    player
      ..videoPlayerController = backend
      ..processing = true;
    await tester.sendKeyEvent(c);
    player.processing = false;
    video.videoState.value = false;
    await tester.sendKeyEvent(c);
    video.videoState.value = true;
    player.isLive = true;
    await tester.sendKeyEvent(c);
    player.isLive = false;
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(c);
    if (Platform.isWindows) {
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      editor.selection = TextSelection(
        baseOffset: 0,
        extentOffset: editor.text.length,
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(c);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(copied, editor.text);
    }
    await tester.tap(find.byType(RichTextField));
    await tester.pump();
    await tester.sendKeyEvent(c);
    expect(video.toggles, expected);
  });

  group('subtitle selection', () {
    late Directory dir;
    late _Detail video;
    late _Player player;
    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('piliplus-subtitles-');
      Hive.init(dir.path);
      GStorage.setting = await Hive.openBox('setting');
      GStorage.video = await Hive.openBox('video');
      GStorage.localCache = await Hive.openBox('localCache');
      // Keep anonymous account initialization offline.
      Request();
      final offline = InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(requestOptions: options, data: {'code': -1}),
        ),
      );
      Request.dio.interceptors.insert(0, offline);
      addTearDown(() => Request.dio.interceptors.remove(offline));
    });
    tearDownAll(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    setUp(() {
      video = _Detail()
        ..heroTag = 'first'
        ..isFileSource = false
        ..addTracks();
      player = video.plPlayerController.videoPlayerController! as _Player;
    });

    test('first track, manual selection, restore and reset', () async {
      await video.toggleSubtitle();
      expect(video.vttSubtitlesIndex.value, 1);
      await video.setSubtitle(2);
      await video.toggleSubtitle();
      expect(video.vttSubtitlesIndex.value, 0);
      await video.toggleSubtitle();
      expect(video.vttSubtitlesIndex.value, 2);
      expect(player.tracks.last, 'memory://en');
      video
        ..onReset()
        ..addTracks();
      await video.toggleSubtitle();
      expect(video.vttSubtitlesIndex.value, 1);
      expect(player.tracks.last, 'memory://zh');
    });

    test('two quick presses wait for the first track to finish', () async {
      player.pending = Completer<void>();
      final first = video.toggleSubtitle();
      final second = video.toggleSubtitle();
      await Future<void>.delayed(Duration.zero);
      expect(player.tracks, ['memory://zh']);
      player.pending!.complete();
      await Future.wait([first, second]);
      expect(player.tracks, ['memory://zh', SubtitleTrack.no().id]);
      expect(video.vttSubtitlesIndex.value, 0);
    });

    for (final reset in [false, true]) {
      test('delayed first download, double press, reset=$reset', () async {
        final started = Completer<void>();
        final release = Completer<void>();
        var requests = 0;
        final interceptor = InterceptorsWrapper(
          onRequest: (options, handler) async {
            requests++;
            if (!started.isCompleted) started.complete();
            await release.future;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'body': [
                    {'from': 0, 'to': 1, 'content': 'test'},
                  ],
                },
              ),
            );
          },
        );
        Request.dio.interceptors.insert(0, interceptor);
        addTearDown(() => Request.dio.interceptors.remove(interceptor));
        video.vttSubtitles.clear();
        video.subtitles.first.subtitleUrl = 'https://example.invalid/track';
        final first = video.toggleSubtitle();
        await started.future;
        final second = video.toggleSubtitle();
        if (reset) video.onReset();
        release.complete();
        await Future.wait([first, second]);
        expect(requests, 1);
        expect(video.vttSubtitlesIndex.value, reset ? -1 : 0);
        if (reset) {
          expect(player.tracks, isEmpty);
          expect(video.vttSubtitles, isEmpty);
        } else {
          expect(player.tracks, [
            startsWith('memory://WEBVTT'),
            SubtitleTrack.no().id,
          ]);
        }
      });
    }

    test('a different page owns the shared player', () async {
      addTearDown(() => PlPlayerController.setPlayOwner(null));
      player.pending = Completer<void>();
      final first = video.toggleSubtitle();
      final second = video.toggleSubtitle();
      await Future<void>.delayed(Duration.zero);
      PlPlayerController.setPlayOwner((tag: 'other', type: null));
      player.pending!.complete();
      await Future.wait([first, second]);
      expect(video.vttSubtitlesIndex.value, -1);
      expect(player.tracks, ['memory://zh']);
    });

    for (final enabled in [true, false]) {
      test(
        'reset discards queued and pending changes (enabled=$enabled)',
        () async {
          if (enabled) await video.setSubtitle(2);
          player.pending = Completer<void>();
          final first = video.toggleSubtitle();
          final second = video.toggleSubtitle();
          await Future<void>.delayed(Duration.zero);
          final count = player.tracks.length;
          video
            ..onReset()
            ..addTracks();
          player.pending!.complete();
          await Future.wait([first, second]);
          expect(video.vttSubtitlesIndex.value, -1);
          expect(player.tracks, hasLength(count));
        },
      );
    }
  });
}
