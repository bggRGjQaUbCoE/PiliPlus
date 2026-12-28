import 'package:PiliPlus/utils/storage_pref.dart';

class GlobalData {
  late int imgQuality = Pref.picQuality;

  num? coins;

  void afterCoin(num coin) {
    if (coins != null) {
      coins = coins! - coin;
    }
  }

  late Set<int> blackMids = Pref.blackMids;

  late bool dynamicsWaterfallFlow = Pref.dynamicsWaterfallFlow;

  late bool showMedal = Pref.showMedal;

  late bool horizontalScreen = Pref.horizontalScreen;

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
