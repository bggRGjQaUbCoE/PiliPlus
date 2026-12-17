import 'package:PiliPlus/plugin/pl_player/utils/player_error_policy.dart';
import 'package:flutter_test/flutter_test.dart';

/// 用 2s 一次的看门狗 tick 驱动，验证 RecoveryBudget 在
/// 「卡住 → refetch → 恢复几秒 → 再卡」序列下最终收敛到 giveUp。
List<WatchdogAction> runWatchdogSequence(
  RecoveryBudget budget, {
  required int stallTicks,
  required int healthyTicks,
  required int cycles,
}) {
  final actions = <WatchdogAction>[];
  for (var i = 0; i < cycles; i++) {
    // 卡住阶段：每 2s tick 决策一次
    var stallSecs = 0;
    for (var j = 0; j < stallTicks; j++) {
      stallSecs += 2;
      budget.onStallTick();
      final action = PlayerErrorPolicy.watchdogAction(
        stallSecs: stallSecs,
        refetchCount: budget.autoRefetch,
      );
      actions.add(action);
      if (action == WatchdogAction.autoRefetch) {
        budget.onRefetchStarted();
        // refetch 后播放器重开，模拟下一次 tick 继续卡住
      }
      if (action == WatchdogAction.giveUp) {
        budget.giveUpNow();
        return actions;
      }
    }
    // 恢复阶段：前进若干 tick（不足以累计 30s 健康时长）
    for (var j = 0; j < healthyTicks; j++) {
      budget.onProgressTick();
    }
  }
  return actions;
}

void main() {
  group('RecoveryBudget 自动 refetch 预算', () {
    test('反复 30s 卡死 → refetch → 恢复几秒 → 再卡：最终耗尽并给出 hint', () {
      final budget = RecoveryBudget();
      final actions = runWatchdogSequence(
        budget,
        stallTicks: 15, // 30s
        healthyTicks: 3, // 6s 健康（不够 30s 衰减）
        cycles: 5,
      );

      // 只允许 2 次 autoRefetch
      expect(
        actions.where((a) => a == WatchdogAction.autoRefetch).length,
        2,
      );
      expect(budget.autoRefetch, PlayerErrorPolicy.maxAutoRefetches);
      // 预算耗尽后 30s 只剩 hint（不再是 autoRefetch）
      expect(
        actions.where((a) => a == WatchdogAction.autoRefetch).length,
        lessThanOrEqualTo(PlayerErrorPolicy.maxAutoRefetches),
      );
      expect(actions.last, WatchdogAction.hint);
    });

    test('同一段持续卡死 90s 会 giveUp，且只置位一次', () {
      final budget = RecoveryBudget();
      final actions = runWatchdogSequence(
        budget,
        stallTicks: 45, // 90s
        healthyTicks: 0,
        cycles: 1,
      );
      expect(actions.contains(WatchdogAction.giveUp), isTrue);
      expect(budget.gaveUp, isTrue);
      // 已 giveUp 后不再因前进 tick 解除
      budget.onProgressTick();
      expect(budget.gaveUp, isTrue);
    });

    test('refetch 本身不清预算：onRefetchStarted 只加 autoRefetch', () {
      final budget = RecoveryBudget()
        ..urlInvalid = 2
        ..transient = 1
        ..onRefetchStarted();
      expect(budget.autoRefetch, 1);
      expect(budget.urlInvalid, 2);
      expect(budget.transient, 1);
      expect(budget.gaveUp, isFalse);
    });

    test('连续健康前进 <30s 不衰减，满 30s 才衰减 1 次', () {
      final budget = RecoveryBudget()
        ..autoRefetch = 2
        ..urlInvalid = 2
        ..transient = 2;

      // 14 次 ×2s = 28s：不衰减
      for (var i = 0; i < 14; i++) {
        expect(budget.onProgressTick(), isFalse);
      }
      expect(budget.autoRefetch, 2);
      expect(budget.urlInvalid, 2);
      expect(budget.transient, 2);

      // 第 15 次 = 30s：各衰减 1
      expect(budget.onProgressTick(), isTrue);
      expect(budget.autoRefetch, 1);
      expect(budget.urlInvalid, 1);
      expect(budget.transient, 1);
    });

    test('卡住会清零健康计数，恢复后需重新累计 30s', () {
      final budget = RecoveryBudget()..autoRefetch = 1;
      for (var i = 0; i < 14; i++) {
        budget.onProgressTick();
      }
      budget.onStallTick(); // 25s 左右卡一下 → 清零
      expect(budget.onProgressTick(), isFalse);
      expect(budget.autoRefetch, 1);
    });

    test('resetForNewMedia 重置全部预算（含 gaveUp）', () {
      final budget = RecoveryBudget()
        ..autoRefetch = 2
        ..urlInvalid = 3
        ..transient = 3
        ..giveUpNow();
      budget.resetForNewMedia();
      expect(budget.autoRefetch, 0);
      expect(budget.urlInvalid, 0);
      expect(budget.transient, 0);
      expect(budget.gaveUp, isFalse);
    });

    test('gaveUp 后 onProgressTick 不再衰减预算', () {
      final budget = RecoveryBudget()
        ..autoRefetch = 2
        ..giveUpNow();
      for (var i = 0; i < 15; i++) {
        expect(budget.onProgressTick(), isFalse);
      }
      expect(budget.autoRefetch, 2);
    });
  });

  group('音频流错误重试预算（与视频共用 decideRetry）', () {
    test('urlInvalid 按 3s/6s/12s 退避后停止', () {
      final delays = <Duration>[];
      var attempt = 0;
      while (true) {
        final decision = PlayerErrorPolicy.decideRetry(
          PlayerErrorKind.urlInvalid,
          attempt,
        );
        if (!decision.shouldRetry) break;
        delays.add(decision.delay!);
        attempt += 1;
        if (attempt > 10) fail('decideRetry 未收敛');
      }
      expect(delays, const [
        Duration(seconds: 3),
        Duration(seconds: 6),
        Duration(seconds: 12),
      ]);
      expect(attempt, 3);
    });

    test('transient 同样 3 次后停止', () {
      var attempt = 0;
      while (PlayerErrorPolicy.decideRetry(
        PlayerErrorKind.transient,
        attempt,
      ).shouldRetry) {
        attempt += 1;
        if (attempt > 10) fail('decideRetry 未收敛');
      }
      expect(attempt, 3);
    });
  });
}
