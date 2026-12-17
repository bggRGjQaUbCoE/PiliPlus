import 'package:PiliPlus/plugin/pl_player/utils/player_error_policy.dart';

/// 看门狗一次 2s 采样的输入。
///
/// [playing] / [buffering] 只进日志：Android 上 mpv 因缓存耗尽进入
/// paused-for-cache 时会发 `playing=false`（controller 里
/// `playerStatus = .paused`），旧实现据此当成「用户暂停」清零卡住计数，
/// 结果画面冻住 105s 也没有任何浮层/自动恢复。是否需要计数只由
/// [userPaused]（用户在 `pause()` 里表达的真实意图）决定。
class WatchdogSample {
  const WatchdogSample({
    required this.position,
    required this.buffered,
    required this.playing,
    required this.buffering,
    required this.userPaused,
    required this.completed,
    required this.refetchCount,
  });

  /// 播放位置（秒）。
  final int position;

  /// 已缓冲进度（秒）。**不**参与健康判定：缓存暂停时它可能仍在前进，
  /// 若把它也算「健康」，画面冻住时看门狗永远认为一切正常。
  final int buffered;

  /// mpv 的 playing（`playerStatus.isPlaying`），仅用于日志/取证。
  final bool playing;

  /// mpv 的 buffering（`isBuffering`），仅用于日志/取证。
  final bool buffering;

  /// 用户主动暂停。看门狗唯一的「跳过计数」条件。
  final bool userPaused;

  /// 播放已结束（`playerStatus.isCompleted`）：终态，不计数。
  final bool completed;

  /// 本次媒体会话已用掉的自动 refetch 次数（`RecoveryBudget.autoRefetch`）。
  final int refetchCount;
}

/// 一次采样的结论。
enum WatchdogTickKind {
  /// 位置前进：健康，卡住计数清零。
  advanced,

  /// 用户主动暂停：不计数（不算卡死）。
  userPaused,

  /// 播放结束：不计数。
  completed,

  /// 位置未前进且用户没暂停：累计卡住。
  stalled,
}

class WatchdogTick {
  const WatchdogTick(
    this.kind, {
    this.stallSeconds = 0,
    this.action = WatchdogAction.none,
  });

  final WatchdogTickKind kind;

  /// 累计的卡住秒数（`advanced`/`userPaused`/`completed` 为 0）。
  final int stallSeconds;

  /// 本次采样应执行的动作（只有 [WatchdogTickKind.stalled] 可能非 none）。
  final WatchdogAction action;

  bool get positionAdvanced => kind == WatchdogTickKind.advanced;
}

/// 看门狗的采样状态机（与 mpv/Flutter 无关，便于离线单测）。
///
/// 规则：
/// - 健康只认 `position` 前进（`buffered` 前进不算）；
/// - 只有 `userPaused` / `completed` 跳过计数，`playing=false` 照常计数；
/// - 两次自动 refetch 之间至少间隔 [PlayerErrorPolicy.autoRefetchStallSeconds]：
///   断网时 2s 一次的 tick 会在 2s 内烧完 2 次额度，联网恢复后再也没有
///   重取机会（真机「重新开网不自动恢复」的直接原因之一）。
class WatchdogTracker {
  static const int tickSeconds = 2;

  /// 连续无进度秒数。
  int stallSeconds = 0;

  int _lastPosition = -1;

  /// 上一次自动 refetch 时的 [stallSeconds]；null 表示本会话还没重取过，
  /// 或期间位置已恢复前进。
  int? _lastAutoRefetchStall;

  void reset() {
    stallSeconds = 0;
    _lastPosition = -1;
    _lastAutoRefetchStall = null;
  }

  WatchdogTick tick(WatchdogSample sample) {
    // 第一拍没有基线：不算前进（起播时 position=0 不能当成健康），
    // 但照样开始计时 —— 卡住秒数就是从看门狗启动/重开时刻起的冻住时长。
    final advanced = _lastPosition >= 0 && sample.position != _lastPosition;
    _lastPosition = sample.position;

    if (advanced) {
      stallSeconds = 0;
      _lastAutoRefetchStall = null;
      return const WatchdogTick(WatchdogTickKind.advanced);
    }
    if (sample.userPaused) {
      stallSeconds = 0;
      return const WatchdogTick(WatchdogTickKind.userPaused);
    }
    if (sample.completed) {
      stallSeconds = 0;
      return const WatchdogTick(WatchdogTickKind.completed);
    }

    stallSeconds += tickSeconds;
    final action = _decide(sample.refetchCount);
    if (action == WatchdogAction.autoRefetch) {
      _lastAutoRefetchStall = stallSeconds;
    }
    return WatchdogTick(
      WatchdogTickKind.stalled,
      stallSeconds: stallSeconds,
      action: action,
    );
  }

  WatchdogAction _decide(int refetchCount) {
    final action = PlayerErrorPolicy.watchdogAction(
      stallSecs: stallSeconds,
      refetchCount: refetchCount,
    );
    if (action != WatchdogAction.autoRefetch) return action;
    final last = _lastAutoRefetchStall;
    if (last != null &&
        stallSeconds < last + PlayerErrorPolicy.autoRefetchStallSeconds) {
      // 距上次自动重取不足一个间隔：上次重取大概正在失败（例如断网），
      // 退回到提示档，把额度留给网络恢复之后。
      return WatchdogAction.hint;
    }
    return action;
  }
}
