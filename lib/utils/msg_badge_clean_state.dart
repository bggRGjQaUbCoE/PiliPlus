/// 首页消息角标的「已清理」状态，对齐官方进入消息中心后的行为。
///
/// 进入消息中心后只隐藏旧未读，不在服务端批量标记已读；退出页面或冷启动
/// 都不恢复旧数字，只有服务端未读数上涨（有新消息）时才重新显示。
class MsgBadgeCleanState {
  int accountMid;
  bool cleaned;
  int? lastTotal;

  MsgBadgeCleanState({
    this.accountMid = 0,
    this.cleaned = false,
    this.lastTotal,
  });

  void markCleaned(int mid) {
    accountMid = mid;
    cleaned = true;
    lastTotal = null;
  }

  /// 返回角标应显示的数字；0 表示不显示。
  int resolve(int mid, int total) {
    if (mid != accountMid) {
      accountMid = mid;
      cleaned = false;
      lastTotal = total;
      return total;
    }
    if (!cleaned) {
      lastTotal = total;
      return total;
    }
    final previous = lastTotal;
    if (previous == null) {
      lastTotal = total;
      return 0;
    }
    if (total > previous) {
      cleaned = false;
      lastTotal = total;
      return total;
    }
    if (total < previous) {
      // 清理期间用户在消息中心读掉了一部分，更新基线以继续识别下一次上涨。
      lastTotal = total;
    }
    return 0;
  }
}
