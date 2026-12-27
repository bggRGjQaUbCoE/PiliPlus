import 'dart:async';

import 'package:PiliPlus/services/audio_focus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an old video cannot release the next audio owner', () async {
    final calls = <bool>[];
    final focus = AudioFocus((value) async {
      calls.add(value);
      return true;
    });
    final video = Object();
    final audio = Object();
    await focus.acquire(video);
    await focus.acquire(audio);
    await focus.release(video);
    expect(calls, [true, true]);
    await focus.release(audio);
    await focus.release(audio);
    expect(calls, [true, true, false]);
  });

  test('dispose during a pending grant abandons it after completion', () async {
    final grant = Completer<bool>();
    final started = Completer<void>();
    final calls = <bool>[];
    final focus = AudioFocus((value) async {
      calls.add(value);
      if (!value) return true;
      started.complete();
      return grant.future;
    });
    final owner = Object();
    final pending = focus.acquire(owner);
    await started.future;
    final closing = focus.release(owner);
    grant.complete(true);
    expect(await pending, isFalse);
    await closing;
    expect(calls, [true, false]);
  });

  test('denied focus is not abandoned', () async {
    final focus = AudioFocus((value) async {
      expect(value, isTrue);
      return false;
    });
    final owner = Object();
    expect(await focus.acquire(owner), isFalse);
    await focus.release(owner);
  });
}
