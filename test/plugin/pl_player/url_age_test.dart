import 'package:PiliPlus/plugin/pl_player/utils/play_url_age.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fetchedAt = DateTime(2026, 12, 10, 12);

  group('PlayUrlAge.isStale', () {
    test('未取过地址（null）不算超龄', () {
      expect(PlayUrlAge.isStale(null, fetchedAt), isFalse);
    });

    test('刚取到地址不算超龄', () {
      expect(PlayUrlAge.isStale(fetchedAt, fetchedAt), isFalse);
      expect(
        PlayUrlAge.isStale(fetchedAt, fetchedAt.add(const Duration(minutes: 1))),
        isFalse,
      );
    });

    test('20 分钟边界：恰好 20 分钟不算超龄', () {
      expect(
        PlayUrlAge.isStale(
          fetchedAt,
          fetchedAt.add(const Duration(minutes: 20)),
        ),
        isFalse,
      );
    });

    test('超过 20 分钟 1 秒算超龄', () {
      expect(
        PlayUrlAge.isStale(
          fetchedAt,
          fetchedAt.add(const Duration(minutes: 20, seconds: 1)),
        ),
        isTrue,
      );
    });

    test('远超阈值算超龄', () {
      expect(
        PlayUrlAge.isStale(
          fetchedAt,
          fetchedAt.add(const Duration(hours: 2)),
        ),
        isTrue,
      );
    });

    test('时钟回拨不判超龄', () {
      expect(
        PlayUrlAge.isStale(
          fetchedAt,
          fetchedAt.subtract(const Duration(minutes: 5)),
        ),
        isFalse,
      );
    });

    test('阈值常量与规格一致（20 分钟）', () {
      expect(PlayUrlAge.maxAge, const Duration(minutes: 20));
    });
  });
}
