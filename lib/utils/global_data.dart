import 'package:PiliPlus/utils/storage_pref.dart';

class GlobalData {
  int imgQuality = Pref.picQuality;

  num? coins;

  void afterCoin(num coin) {
    if (coins != null) {
      coins = coins! - coin;
    }
  }

  Set<int> blackMids = Pref.blackMids;

  bool dynamicsWaterfallFlow = Pref.dynamicsWaterfallFlow;

  bool showMedal = Pref.showMedal;

  /// 导入设置归档后刷新构造期快照的 `Pref` 字段（B3-08）。
  ///
  /// `imgQuality`/`dynamicsWaterfallFlow`/`showMedal` 在单例构造时读取一次，
  /// 导入归档后箱内值已变，但快照不会自动跟上 ⇒ 导入完成后调用本方法回填。
  /// `blackMids` 不在此列：它由 `_importBlacklist` 就地覆盖，已有引用自动可见。
  void reloadFromPref() {
    imgQuality = Pref.picQuality;
    dynamicsWaterfallFlow = Pref.dynamicsWaterfallFlow;
    showMedal = Pref.showMedal;
    horizontalScreen = Pref.horizontalScreen;
  }

  bool horizontalScreen = Pref.horizontalScreen;

  // 私有构造函数
  GlobalData._();

  // 单例实例
  static final GlobalData _instance = GlobalData._();

  // 获取全局实例
  factory GlobalData() => _instance;
}

extension IterableExt<E> on Iterable<E> {
  Iterable<E> whereNotBlocked(Object? /* mid */ Function(E element) test) =>
      where((e) => !GlobalData().blackMids.contains(test(e)));
}
