import 'package:PiliPlus/tcp/live.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reconnectDelay 指数退避且封顶 30s', () {
    expect(reconnectDelay(1), const Duration(seconds: 1));
    expect(reconnectDelay(2), const Duration(seconds: 2));
    expect(reconnectDelay(3), const Duration(seconds: 4));
    expect(reconnectDelay(4), const Duration(seconds: 8));
    expect(reconnectDelay(5), const Duration(seconds: 16));
    expect(reconnectDelay(6), const Duration(seconds: 30));
    // 次数再大也不能溢出/超过上限
    expect(reconnectDelay(64), const Duration(seconds: 30));
    expect(reconnectDelay(0), const Duration(seconds: 1));
    expect(reconnectDelay(-3), const Duration(seconds: 1));
  });

  test('reconnectDelay 严格单调不减', () {
    var previous = Duration.zero;
    for (var attempt = 1; attempt <= 8; attempt++) {
      final delay = reconnectDelay(attempt);
      expect(delay >= previous, isTrue, reason: 'attempt=$attempt');
      previous = delay;
    }
    expect(previous, const Duration(seconds: 30));
  });
}
