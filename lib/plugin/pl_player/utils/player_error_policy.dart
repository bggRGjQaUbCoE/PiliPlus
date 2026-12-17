/// 播放错误分类与重试/看门狗决策的纯逻辑。
///
/// 与 mpv / media_kit / Flutter 无关，便于离线单测
/// （见 `test/plugin/pl_player/player_error_policy_test.dart`）。
///
/// 分类来源是 mpv 的日志前缀（media_kit 把 `level=error` 且
/// prefix ∈ {file, ffmpeg, vd, ad, cplayer, stream} 的日志灌进
/// `Player.stream.error`），因此这里匹配的是 mpv 原始事件文本。
abstract final class PlayerErrorPolicy {
  /// 每类错误最多的重试次数（urlInvalid=refetch / transient=reopen）。
  static const int maxRetries = 3;

  /// 退避序列：第 1/2/3 次重试前分别等待 3s / 6s / 12s。
  static const List<Duration> retryBackoff = [
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 12),
  ];

  /// 卡住多久开始在 UI 提示。
  static const int hintStallSeconds = 10;

  /// 卡住多久自动重新获取播放地址。
  static const int autoRefetchStallSeconds = 30;

  /// 卡住多久放弃自动恢复、置为错误态。
  static const int giveUpStallSeconds = 90;

  /// 一次播放内自动 refetch 的次数上限。
  static const int maxAutoRefetches = 2;

  static const List<String> _urlInvalidPatterns = [
    'http error 403',
    'http error 404',
    'http error 410',
    'failed to open https://',
    'can not open external file',
  ];

  static const List<String> _transientPatterns = [
    'tcp: ffurl_read returned',
    'timed out',
    'timeout',
  ];

  static const List<String> _codecPatterns = [
    'could not open codec',
    'codec',
  ];

  /// 把 mpv 错误事件归纳为四类。
  ///
  /// - `urlInvalid`：HTTP 403/404/410、无法打开 https 地址 → 地址失效，应重新拉 playurl
  /// - `transient`：TCP 读失败 / 超时 → 网络抖动，重开同一地址即可
  /// - `codec`：解码器不可用 → 提示切换软解，不自动重试
  /// - `other`：其余（含 `error running`），仅上报
  static PlayerErrorKind classifyPlayerError(String event) {
    final text = event.toLowerCase();
    if (_codecPatterns.any(text.contains)) {
      return PlayerErrorKind.codec;
    }
    if (_urlInvalidPatterns.any(text.contains)) {
      return PlayerErrorKind.urlInvalid;
    }
    if (_transientPatterns.any(text.contains)) {
      return PlayerErrorKind.transient;
    }
    return PlayerErrorKind.other;
  }

  /// 给定错误类型与已尝试次数，决定下一次动作和退避时长。
  ///
  /// [attempt] 是已经执行过的重试次数（首次为 0）。
  static RetryDecision decideRetry(PlayerErrorKind kind, int attempt) {
    final RetryAction action;
    switch (kind) {
      case PlayerErrorKind.urlInvalid:
        action = RetryAction.refetch;
      case PlayerErrorKind.transient:
        action = RetryAction.reopen;
      case PlayerErrorKind.codec:
      case PlayerErrorKind.other:
        return const RetryDecision(RetryAction.none);
    }
    if (attempt >= maxRetries) {
      return const RetryDecision(RetryAction.none);
    }
    final index = attempt < 0 ? 0 : attempt;
    return RetryDecision(action, delay: retryBackoff[index]);
  }

  /// 看门狗按已累计的卡住秒数给出动作（档位映射）。
  ///
  /// 是否计数（位置前进 / 用户暂停 / 播放结束）由 `WatchdogTracker` 判断：
  /// 这里**没有** `playing` 参数，因为 Android 上 mpv 缓存耗尽会发
  /// `playing=false`，把它当「暂停」会让看门狗永远不报卡死。
  static WatchdogAction watchdogAction({
    required int stallSecs,
    required int refetchCount,
  }) {
    if (stallSecs <= 0) {
      return WatchdogAction.none;
    }
    if (stallSecs >= giveUpStallSeconds) {
      return WatchdogAction.giveUp;
    }
    if (stallSecs >= autoRefetchStallSeconds &&
        refetchCount < maxAutoRefetches) {
      return WatchdogAction.autoRefetch;
    }
    if (stallSecs >= hintStallSeconds) {
      return WatchdogAction.hint;
    }
    return WatchdogAction.none;
  }
}

/// 播放错误分类。
enum PlayerErrorKind { urlInvalid, transient, codec, other }

/// 一次重试动作。
enum RetryAction { refetch, reopen, none }

/// 看门狗动作档位。
enum WatchdogAction { none, hint, autoRefetch, giveUp }

/// [PlayerErrorPolicy.decideRetry] 的结果。
class RetryDecision {
  const RetryDecision(this.action, {this.delay});

  final RetryAction action;

  /// null 表示不重试。
  final Duration? delay;

  bool get shouldRetry => action != RetryAction.none && delay != null;

  @override
  bool operator ==(Object other) =>
      other is RetryDecision && other.action == action && other.delay == delay;

  @override
  int get hashCode => Object.hash(action, delay);
}

/// 一次媒体会话内的恢复预算（自动 refetch / 流错误重试 / 放弃标记）。
///
/// 之前把计数放在 controller 里、progress 时直接清零，导致
/// 「卡住 → refetch → 前进几秒 → 再卡」可以无限重取、90s giveUp 永远
/// 到不了。预算规则：
/// - `resetForNewMedia()` 只在新媒体（用户打开/切 P/换画质）时调用；
/// - 自动 refetch 与流错误重试用 [autoRefetch]/[urlInvalid]/[transient]
///   各自累计，refetch 本身**不**清预算；
/// - 连续健康前进累计 [healthyDecaySeconds] 秒才衰减 1 次（长视频恢复
///   久了可以重新获得重试额度），卡住立即清零健康计数；
/// - [gaveUp] 只能由 [resetForNewMedia] 解除。
class RecoveryBudget {
  RecoveryBudget();

  /// 连续健康前进多少秒才衰减一次预算。
  static const int healthyDecaySeconds = 30;

  int autoRefetch = 0;
  int urlInvalid = 0;
  int transient = 0;
  bool gaveUp = false;

  int _healthySecs = 0;

  /// 看门狗发现「正在播放但进度未前进」：健康计数清零。
  void onStallTick() {
    _healthySecs = 0;
  }

  /// 看门狗发现进度前进：累计健康时长，满 [healthyDecaySeconds] 后
  /// 各类计数各减 1（不低于 0）。返回是否真的发生了衰减。
  bool onProgressTick({int secs = 2}) {
    if (gaveUp) return false;
    _healthySecs += secs;
    if (_healthySecs < healthyDecaySeconds) return false;
    _healthySecs = 0;
    var decayed = false;
    if (autoRefetch > 0) {
      autoRefetch -= 1;
      decayed = true;
    }
    if (urlInvalid > 0) {
      urlInvalid -= 1;
      decayed = true;
    }
    if (transient > 0) {
      transient -= 1;
      decayed = true;
    }
    return decayed;
  }

  /// 开始一次自动 refetch（占用一次额度）。
  void onRefetchStarted() {
    autoRefetch += 1;
  }

  /// 用户打开新视频 / 切 P / 换画质：重置整个会话预算。
  void resetForNewMedia() {
    autoRefetch = 0;
    urlInvalid = 0;
    transient = 0;
    gaveUp = false;
    _healthySecs = 0;
  }

  /// 90s 卡死：停止自动恢复，直到 [resetForNewMedia]。
  void giveUpNow() {
    gaveUp = true;
  }
}
