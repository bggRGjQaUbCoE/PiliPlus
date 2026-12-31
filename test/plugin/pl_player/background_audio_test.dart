import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/utils/background_audio.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

class _Network implements Connectivity {
  final changes = StreamController<List<ConnectivityResult>>.broadcast();
  late final current = Completer<List<ConnectivityResult>>();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() => current.future;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream;
}

void main() {
  const delay = Duration(seconds: 3);
  late _Network network;
  late BackgroundAudio audio;
  late List<String> commands;
  late bool hasVideo;
  late bool canSwitch;
  late bool inPip;

  void sync() {
    final selection = audio.selectVideo(
      canSwitch: canSwitch,
      inPip: inPip,
      hasVideo: hasVideo,
    );
    if (selection != null) {
      commands.add(selection);
      hasVideo = selection == 'auto';
    }
  }

  setUp(() {
    hasVideo = canSwitch = true;
    inPip = false;
    commands = [];
    network = _Network();
    audio = BackgroundAudio(sync, connectivity: network);
  });

  tearDown(() {
    audio.dispose();
    network.changes.close();
  });

  testWidgets('off and short background trips do not touch playback', (
    tester,
  ) async {
    audio.enter(.off);
    await tester.pump(delay);
    audio.enter(.always);
    await tester.pump(const Duration(seconds: 2));
    audio.leave();
    await tester.pump(delay);
    expect(commands, isEmpty);
    expect(network.changes.hasListener, isFalse);
  });

  testWidgets('auto disables each new video and restores only once', (
    tester,
  ) async {
    audio.enter(.always);
    await tester.pump(delay);
    sync();
    expect(commands, ['no']);
    hasVideo = true; // The next item has its own file-local mpv options.
    sync();
    audio
      ..leave()
      ..leave();
    expect(commands, ['no', 'no', 'auto']);
  });

  testWidgets('never overrides a manual audio-only selection', (tester) async {
    hasVideo = false;
    audio.enter(.always);
    await tester.pump(delay);
    audio.leave();
    expect(commands, isEmpty);
  });

  testWidgets('skips unsupported sources and respects picture-in-picture', (
    tester,
  ) async {
    canSwitch = false;
    audio.enter(.always);
    await tester.pump(delay);
    canSwitch = true;
    inPip = true;
    sync();
    expect(commands, isEmpty);
    inPip = false;
    sync();
    inPip = true;
    sync();
    audio.leave();
    expect(commands, ['no', 'auto']);
  });

  testWidgets('cellular follows network changes including VPN and Wi-Fi', (
    tester,
  ) async {
    audio.enter(.cellular);
    await tester.pump(delay);
    network.current.complete([.mobile, .vpn]);
    await tester.pump();
    expect(commands, ['no']);
    network.changes.add([.none]);
    network.changes.add([.mobile]);
    network.changes.add([.wifi, .mobile]);
    await tester.pump();
    expect(commands, ['no', 'auto']);
    network.changes.add([.vpn]);
    network.changes.add([.mobile]);
    await tester.pump();
    audio.leave();
    expect(commands, ['no', 'auto', 'no', 'auto']);
    expect(network.changes.hasListener, isFalse);
  });

  testWidgets('new network event wins over a stale snapshot', (tester) async {
    audio.enter(.cellular);
    await tester.pump(delay);
    network.changes.add([.wifi]);
    await tester.pump();
    network.current.complete([.mobile]);
    await tester.pump();
    expect(commands, isEmpty);
    audio.leave();
  });

  testWidgets('late mobile result after foreground return is ignored', (
    tester,
  ) async {
    audio.enter(.cellular);
    await tester.pump(delay);
    audio.leave();
    network.current.complete([.mobile]);
    await tester.pump();
    expect(commands, isEmpty);
  });

  testWidgets('dispose cancels delayed selection', (tester) async {
    audio
      ..enter(.always)
      ..dispose();
    await tester.pump(delay);
    expect(commands, isEmpty);
  });
}
