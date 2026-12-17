import 'package:PiliPlus/plugin/pl_player/utils/player_error_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('classifyPlayerError', () {
    test('403 判为 urlInvalid', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError(
          'https: HTTP error 403 Forbidden',
        ),
        PlayerErrorKind.urlInvalid,
      );
    });

    test('404 / 410 判为 urlInvalid', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError(
          'https: HTTP error 404 Not Found',
        ),
        PlayerErrorKind.urlInvalid,
      );
      expect(
        PlayerErrorPolicy.classifyPlayerError('https: HTTP error 410 Gone'),
        PlayerErrorKind.urlInvalid,
      );
    });

    test('Failed to open https:// 判为 urlInvalid', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError(
          'Failed to open https://upos-sz.example.com/video.m4s.',
        ),
        PlayerErrorKind.urlInvalid,
      );
    });

    test('Can not open external file 判为 urlInvalid', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError(
          'Can not open external file https://upos.example.com/x.m4s.',
        ),
        PlayerErrorKind.urlInvalid,
      );
    });

    test('tcp: ffurl_read returned 判为 transient', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError(
          'tcp: ffurl_read returned 0xdfb9b0bb',
        ),
        PlayerErrorKind.transient,
      );
    });

    test('timeout 判为 transient', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError('http: request timed out'),
        PlayerErrorKind.transient,
      );
    });

    test('Could not open codec 判为 codec', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError(
          'Could not open codec: Invalid data found',
        ),
        PlayerErrorKind.codec,
      );
    });

    test('error running 判为 other', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError('error running command'),
        PlayerErrorKind.other,
      );
    });

    test('大小写与未知文本兜底为 other', () {
      expect(
        PlayerErrorPolicy.classifyPlayerError(
          'failed to open HTTPS://example.com/a.m4s',
        ),
        PlayerErrorKind.urlInvalid,
      );
      expect(
        PlayerErrorPolicy.classifyPlayerError('something unexpected'),
        PlayerErrorKind.other,
      );
      expect(
        PlayerErrorPolicy.classifyPlayerError(''),
        PlayerErrorKind.other,
      );
    });
  });

  group('decideRetry', () {
    test('urlInvalid 退避 3s/6s/12s 后放弃', () {
      expect(
        PlayerErrorPolicy.decideRetry(PlayerErrorKind.urlInvalid, 0),
        isA<RetryDecision>()
            .having((d) => d.action, 'action', RetryAction.refetch)
            .having((d) => d.delay, 'delay', const Duration(seconds: 3)),
      );
      expect(
        PlayerErrorPolicy.decideRetry(PlayerErrorKind.urlInvalid, 1).delay,
        const Duration(seconds: 6),
      );
      expect(
        PlayerErrorPolicy.decideRetry(PlayerErrorKind.urlInvalid, 2).delay,
        const Duration(seconds: 12),
      );
      final exhausted = PlayerErrorPolicy.decideRetry(
        PlayerErrorKind.urlInvalid,
        3,
      );
      expect(exhausted.action, RetryAction.none);
      expect(exhausted.delay, isNull);
    });

    test('transient 上限 3 次 reopen', () {
      expect(
        PlayerErrorPolicy.decideRetry(PlayerErrorKind.transient, 0).action,
        RetryAction.reopen,
      );
      expect(
        PlayerErrorPolicy.decideRetry(PlayerErrorKind.transient, 2).action,
        RetryAction.reopen,
      );
      expect(
        PlayerErrorPolicy.decideRetry(PlayerErrorKind.transient, 3).action,
        RetryAction.none,
      );
    });

    test('codec / other 不重试', () {
      for (final kind in [PlayerErrorKind.codec, PlayerErrorKind.other]) {
        final decision = PlayerErrorPolicy.decideRetry(kind, 0);
        expect(decision.action, RetryAction.none);
        expect(decision.delay, isNull);
      }
    });

    test('负 attempt 不越界（按首次退避处理）', () {
      expect(
        PlayerErrorPolicy.decideRetry(PlayerErrorKind.urlInvalid, -1).delay,
        const Duration(seconds: 3),
      );
    });
  });

  group('watchdogAction', () {
    WatchdogAction action({required int stallSecs, int refetchCount = 0}) =>
        PlayerErrorPolicy.watchdogAction(
          stallSecs: stallSecs,
          refetchCount: refetchCount,
        );

    test('不卡 → none', () {
      expect(action(stallSecs: 0), WatchdogAction.none);
    });

    test('>=10s → hint', () {
      expect(action(stallSecs: 9), WatchdogAction.none);
      expect(action(stallSecs: 10), WatchdogAction.hint);
      expect(action(stallSecs: 29), WatchdogAction.hint);
    });

    test('>=30s 且未超重取上限 → autoRefetch', () {
      expect(action(stallSecs: 30), WatchdogAction.autoRefetch);
      expect(
        action(stallSecs: 60, refetchCount: 1),
        WatchdogAction.autoRefetch,
      );
    });

    test('>=30s 但重取次数用尽 → 回到 hint', () {
      expect(action(stallSecs: 60, refetchCount: 2), WatchdogAction.hint);
    });

    test('>=90s → giveUp（优先于其他档位）', () {
      expect(action(stallSecs: 90), WatchdogAction.giveUp);
      expect(action(stallSecs: 200, refetchCount: 2), WatchdogAction.giveUp);
    });

    // 「playing=false / buffering=false 是否算卡死」的判定已移到
    // WatchdogTracker（见 test/plugin/pl_player/watchdog_tracker_test.dart），
    // 本函数只按已累计秒数映射档位。
  });
}
