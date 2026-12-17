/// 播放地址（playurl）年龄判定：B 站 playurl 带签名有效期，
/// 长时间挂起/切清晰度时旧地址可能已失效，需要重新拉取。
abstract final class PlayUrlAge {
  /// 超过该年龄视为可能过期（与 `pages/video/controller.dart` 的
  /// `updatePlayer` / `didPopNext` 重取阈值一致）。
  static const Duration maxAge = Duration(minutes: 20);

  /// [fetchedAt] 为 null（尚未取过地址）时不判超龄。
  /// 时钟回拨（[now] 早于 [fetchedAt]）同样不判超龄。
  static bool isStale(DateTime? fetchedAt, DateTime now) {
    if (fetchedAt == null) return false;
    return now.difference(fetchedAt) > maxAge;
  }
}
