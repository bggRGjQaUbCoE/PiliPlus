import 'package:PiliPlus/pages/danmaku/segment_retry.dart';
import 'package:PiliPlus/pages/danmaku/segment_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seek retains neighbours and invalidates old segment replies', () {
    final window = SegmentWindow<int>();
    final old = window.begin(3);
    final previous = window.begin(4);
    window.moveTo(5);
    expect(window[3], isNull);
    expect(window[4], same(previous));
    window
      ..begin(5)
      ..moveTo(3);
    expect(window[5], isNull);
    expect(window.begin(3), isNot(same(old)));
    expect(window[4], same(previous));
    window.clear();
    expect(window[4], isNull);
  });

  test('eviction drops distant failures in both directions', () {
    final retry = SegmentRetry()
      ..failed(1, 0)
      ..failed(3, 0)
      ..failed(8, 0)
      ..retainAround(4);
    expect(retry.canRequest(1, 100), isTrue);
    expect(retry.canRequest(3, 100), isFalse);
    expect(retry.canRequest(8, 100), isTrue);
  });
  test('retry intervals double and stop growing at 30 seconds', () {
    final retry = SegmentRetry();
    var now = 0;
    for (final seconds in [1, 2, 4, 8, 16, 30, 30]) {
      expect(retry.canRequest(0, now), isTrue);
      retry.failed(0, now);
      now += seconds * 1000;
      expect(retry.canRequest(0, now - 1), isFalse);
    }
    expect(retry.canRequest(0, now), isTrue);
  });

  test(
    'seeking to a different segment is independent and success resets delay',
    () {
      final retry = SegmentRetry()..failed(0, 100);
      expect(retry.canRequest(1, 101), isTrue);
      retry
        ..failed(1, 500)
        ..succeeded(0)
        ..failed(0, 1200);
      expect(retry.canRequest(1, 1300), isFalse);
      expect(retry.canRequest(0, 2199), isFalse);
      expect(retry.canRequest(0, 2200), isTrue);
    },
  );
}
