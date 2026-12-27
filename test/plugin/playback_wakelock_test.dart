import 'package:PiliPlus/plugin/pl_player/utils/playback_wakelock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'hidden live playback releases once and restores only while playing',
    () {
      final events = <bool>[];
      final policy = PlaybackWakeLock(events.add);
      void sync(bool visible, {bool playing = true, bool audio = false}) =>
          policy.update(visible: visible, playing: playing, audioOnly: audio);
      sync(true);
      sync(false);
      sync(false);
      sync(true, playing: false);
      sync(true, audio: true);
      expect(events, [true, false]);
      sync(true);
      sync(true);
      sync(true, audio: true);
      expect(events, [true, false, true, false]);
    },
  );
}
