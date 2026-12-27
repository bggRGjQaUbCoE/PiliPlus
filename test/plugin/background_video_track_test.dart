import 'package:PiliPlus/plugin/pl_player/utils/background_video_track.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('background video track', () {
    late BackgroundVideoTrack gate;
    late Map<String, String> tracks;
    late List<String> writes;
    late bool eligible;
    const wait = Duration(seconds: 2);
    setUp(() {
      gate = BackgroundVideoTrack();
      tracks = {'vid': '3', 'aid': '1'};
      writes = [];
      eligible = true;
    });
    void sync({bool visible = false, bool playing = true, bool audio = false}) {
      gate.sync(
        visible: visible,
        audioOnly: audio,
        playing: playing,
        eligible: () => eligible,
        read: (key) => tracks[key] ?? '',
        select: (id) {
          writes.add(id);
          tracks['vid'] = id;
        },
      );
    }

    testWidgets('restore the same track even after a background pause', (
      tester,
    ) async {
      sync();
      await tester.pump(wait);
      expect(writes, ['no']);
      sync(playing: false);
      sync(visible: true, playing: false);
      sync(visible: true);
      expect(writes, ['no', '3']);
    });
    testWidgets('brief switches and delayed PiP do not disable video', (
      tester,
    ) async {
      sync();
      await tester.pump(const Duration(seconds: 1));
      sync(visible: true);
      await tester.pump(wait);
      sync();
      eligible = false;
      await tester.pump(wait);
      expect(writes, isEmpty);
    });
    testWidgets(
      'no audio, manual listening and paused playback stay untouched',
      (tester) async {
        sync(playing: false);
        await tester.pump(wait);
        sync(audio: true);
        await tester.pump(wait);
        tracks['aid'] = 'no';
        sync();
        await tester.pump(wait);
        expect(writes, isEmpty);
      },
    );
    testWidgets('source replacement cancels pending and active overrides', (
      tester,
    ) async {
      sync();
      gate.reset();
      await tester.pump(wait);
      expect(writes, isEmpty);
      sync();
      await tester.pump(wait);
      gate.reset();
      sync(visible: true);
      expect(writes, ['no']);
    });
  });
}
