import 'package:PiliPlus/plugin/pl_player/utils/player_error_policy.dart';
import 'package:PiliPlus/plugin/pl_player/utils/watchdog.dart';
import 'package:flutter_test/flutter_test.dart';

/// 一次 2s 采样（默认：位置在前进的健康播放）。
WatchdogSample sample({
  int position = 100,
  int buffered = 200,
  bool playing = true,
  bool buffering = false,
  bool userPaused = false,
  bool completed = false,
  int refetchCount = 0,
}) => WatchdogSample(
  position: position,
  buffered: buffered,
  playing: playing,
  buffering: buffering,
  userPaused: userPaused,
  completed: completed,
  refetchCount: refetchCount,
);

/// 真机断网时的采样：画面冻住。
///
/// Android 上 mpv 缓存耗尽进入 paused-for-cache 会发 `playing=false`
/// （controller 把 `playerStatus` 置 `.paused`），同时 `isBuffering` 为 true。
/// 旧实现据此当成「用户暂停」清零卡住计数 —— 这正是真机上断网 105s
/// 没有任何浮层的原因。
WatchdogSample frozenAndroid({int refetchCount = 0}) => sample(
  position: 100,
  buffered: 200,
  playing: false,
  buffering: true,
  userPaused: false,
  refetchCount: refetchCount,
);

void main() {
  group('WatchdogTracker 健康判定', () {
    test('位置一直不动：每次采样累加 2s', () {
      final tracker = WatchdogTracker();
      expect(tracker.tick(sample()).stallSeconds, 2);
      expect(tracker.tick(sample()).stallSeconds, 4);
      expect(tracker.stallSeconds, 4);
    });

    test('位置前进 → advanced 并清零卡住计数', () {
      final tracker = WatchdogTracker();
      tracker.tick(sample(position: 100));
      tracker.tick(sample(position: 100));
      expect(tracker.stallSeconds, 4);

      final recovered = tracker.tick(sample(position: 102));
      expect(recovered.kind, WatchdogTickKind.advanced);
      expect(recovered.positionAdvanced, isTrue);
      expect(recovered.stallSeconds, 0);
      expect(tracker.stallSeconds, 0);
      expect(recovered.action, WatchdogAction.none);
    });

    test('buffered 前进但 position 冻住 → 仍算卡住（buffered 不参与健康判定）', () {
      final tracker = WatchdogTracker();
      var tick = tracker.tick(sample(position: 100, buffered: 200));
      expect(tick.kind, WatchdogTickKind.stalled);
      expect(tick.stallSeconds, 2);
      // 还在下载（buffered 一直涨），但画面不动
      for (var i = 1; i <= 14; i++) {
        tick = tracker.tick(sample(position: 100, buffered: 200 + i * 10));
      }
      expect(tick.stallSeconds, 30);
      expect(tick.action, WatchdogAction.autoRefetch);
    });

    test('用户主动暂停 → 不计数，且把已累计的卡住清零', () {
      final tracker = WatchdogTracker();
      tracker.tick(sample(position: 100));
      tracker.tick(sample(position: 100));
      expect(tracker.stallSeconds, 4);

      final paused = tracker.tick(sample(position: 100, userPaused: true));
      expect(paused.kind, WatchdogTickKind.userPaused);
      expect(paused.stallSeconds, 0);
      expect(paused.action, WatchdogAction.none);
      expect(tracker.stallSeconds, 0);

      // 暂停多久都不报警
      for (var i = 0; i < 60; i++) {
        expect(
          tracker.tick(sample(position: 100, userPaused: true)).action,
          WatchdogAction.none,
        );
      }
    });

    test('播放结束 → 不计数', () {
      final tracker = WatchdogTracker();
      tracker.tick(sample(position: 100));
      final done = tracker.tick(sample(position: 100, completed: true));
      expect(done.kind, WatchdogTickKind.completed);
      expect(done.action, WatchdogAction.none);
      expect(tracker.stallSeconds, 0);
    });
  });

  group('Android 缓存暂停（playing=false）必须照样报警', () {
    test(
      'playing=false + buffering=true + 用户没暂停 → 10s 提示 / 30s 重取 / 90s 放弃',
      () {
        final tracker = WatchdogTracker();
        final actions = <int, WatchdogAction>{};
        for (var secs = 2; secs <= 90; secs += WatchdogTracker.tickSeconds) {
          actions[secs] = tracker.tick(frozenAndroid()).action;
        }
        expect(actions[8], WatchdogAction.none);
        expect(actions[10], WatchdogAction.hint);
        expect(actions[28], WatchdogAction.hint);
        expect(actions[30], WatchdogAction.autoRefetch);
        expect(actions[88], WatchdogAction.hint);
        expect(actions[90], WatchdogAction.giveUp);
        expect(tracker.stallSeconds, 90);
      },
    );

    test('buffering=false（解复用卡住）同样报警', () {
      final tracker = WatchdogTracker();
      WatchdogTick tick = tracker.tick(
        sample(position: 100, playing: false, buffering: false),
      );
      for (var i = 0; i < 14; i++) {
        tick = tracker.tick(
          sample(position: 100, playing: false, buffering: false),
        );
      }
      expect(tick.stallSeconds, 30);
      expect(tick.action, WatchdogAction.autoRefetch);
    });
  });

  group('自动 refetch 间隔（重新联网后还能恢复）', () {
    test('断网时 30s/60s 各重取一次（不是 30s/32s 烧完额度），90s 放弃', () {
      final budget = RecoveryBudget();
      final tracker = WatchdogTracker();
      final log = <({int secs, WatchdogAction action})>[];
      for (var s = 2; s <= 90; s += WatchdogTracker.tickSeconds) {
        final tick = tracker.tick(
          frozenAndroid(refetchCount: budget.autoRefetch),
        );
        log.add((secs: s, action: tick.action));
        if (tick.action == WatchdogAction.autoRefetch) {
          budget.onRefetchStarted();
        }
      }

      expect(
        [
          for (final e in log)
            if (e.action == WatchdogAction.autoRefetch) e.secs,
        ],
        [30, 60],
      );
      expect(budget.autoRefetch, PlayerErrorPolicy.maxAutoRefetches);
      expect(log.last.action, WatchdogAction.giveUp);
    });

    test('重取一直失败时 32s 不会立刻重复重取（额度留给联网后）', () {
      final budget = RecoveryBudget();
      final tracker = WatchdogTracker();
      final log = <({int secs, WatchdogAction action})>[];
      for (var s = 2; s <= 58; s += WatchdogTracker.tickSeconds) {
        final tick = tracker.tick(
          frozenAndroid(refetchCount: budget.autoRefetch),
        );
        log.add((secs: s, action: tick.action));
        if (tick.action == WatchdogAction.autoRefetch) {
          budget.onRefetchStarted();
        }
      }
      expect(
        log.where((e) => e.action == WatchdogAction.autoRefetch).length,
        1,
      );
      expect(log.last.action, WatchdogAction.hint);
    });

    test('网络在 40s 恢复 → 60s 的重取成功并重新开始计时', () {
      final budget = RecoveryBudget();
      final tracker = WatchdogTracker();
      var now = 0;
      for (var s = 2; s <= 60; s += WatchdogTracker.tickSeconds) {
        now = s;
        final tick = tracker.tick(
          frozenAndroid(refetchCount: budget.autoRefetch),
        );
        if (tick.action != WatchdogAction.autoRefetch) continue;
        budget.onRefetchStarted();
        // 联网恢复后重取成功 → controller 重开媒体（_stopWatchdog/_startWatchdog）
        if (now >= 40) tracker.reset();
      }
      expect(now, 60);
      expect(budget.autoRefetch, 2);
      expect(tracker.stallSeconds, 0);

      // 重开后的第一拍不算前进，位置一推进就回到 health
      expect(tracker.tick(sample(position: 40)).kind, WatchdogTickKind.stalled);
      expect(
        tracker.tick(sample(position: 42)).kind,
        WatchdogTickKind.advanced,
      );
    });
  });
}
