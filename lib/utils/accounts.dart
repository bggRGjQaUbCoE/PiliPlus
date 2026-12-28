import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart' show Options;
import 'package:hive_ce/hive.dart';

abstract final class Accounts {
  static late final Box<LoginAccount> account;
  static final List<Account> accountMode = List.filled(
    AccountType.values.length,
    AnonymousAccount(),
  );
  static bool get isMainVip => Pref.userInfoCache?.vipStatus == 1;
  static bool get isVideoVip => main == video ? isMainVip : true;
  static Account get main => accountMode[AccountType.main.index];
  static Account get video => accountMode[AccountType.video.index];
  static Account get heartbeat => accountMode[AccountType.heartbeat.index];
  static Account get history {
    final heartbeat = Accounts.heartbeat;
    if (heartbeat is AnonymousAccount) {
      return Accounts.main;
    }
    return heartbeat;
  }
  // static set main(Account account) => set(AccountType.main, account);

  static Future<void> init() async {
    account = await Hive.openBox(
      'account',
      compactionStrategy: (int entries, int deletedEntries) {
        return deletedEntries > 2;
      },
    );
  }

  static Future<void> refresh() {
    for (final a in account.values) {
      for (final t in a.type) {
        accountMode[t.index] = a;
      }
    }
    return Future.wait(
      (accountMode.toSet()..removeWhere((i) => i.activated)).map(
        Request.buvidActive,
      ),
    );
  }

  static Future<void> clear() async {
    await account.clear();
    for (int i = 0; i < AccountType.values.length; i++) {
      accountMode[i] = AnonymousAccount();
    }
    await AnonymousAccount().delete();
    Request.buvidActive(AnonymousAccount());
  }

  static Future<void> deleteAll(Set<Account> accounts) async {
    final isLoginMain = Accounts.main.isLogin;
    for (int i = 0; i < AccountType.values.length; i++) {
      if (accounts.contains(accountMode[i])) {
        accountMode[i] = AnonymousAccount();
      }
    }
    await Future.wait(accounts.map((i) => i.delete()));
    if (isLoginMain && !Accounts.main.isLogin) {
      await LoginUtils.onLogoutMain();
    }
  }

  static Future<void> set(AccountType key, Account account) async {
    final oldAccount = accountMode[key.index]..type.remove(key);
    accountMode[key.index] = account..type.add(key);
    await Future.wait([?account.onChange(), ?oldAccount.onChange()]);
    if (!account.activated) await Request.buvidActive(account);
    switch (key) {
      case AccountType.main:
        await (account.isLogin
            ? LoginUtils.onLoginMain()
            : LoginUtils.onLogoutMain());
        break;
      case AccountType.heartbeat:
        MineController.anonymity.value = !account.isLogin;
        break;
      default:
        break;
    }
  }

  @pragma("vm:prefer-inline")
  static Account get(AccountType key) {
    return accountMode[key.index];
  }

  static Future<void> importJsonAccount(Map<String, dynamic> json) async {
    final res = json.map(
      (key, value) => MapEntry(key, LoginAccount.fromJson(value)),
    );
    await Accounts.account.putAll(res);
    await Accounts.refresh();
    MineController.anonymity.value = !Accounts.heartbeat.isLogin;
    if (Accounts.main.isLogin) {
      await LoginUtils.onLoginMain();
    }
  }

  static const String _profileCacheKey = 'accountProfileCache';

  static Map<String, dynamic> _profileCache() {
    final value = GStorage.setting.get(_profileCacheKey);
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v));
    }
    return <String, dynamic>{};
  }

  /// 读取本地缓存的账号头像/昵称
  static ({String? face, String? uname}) getAccountProfile(int mid) {
    if (mid == 0) return (face: null, uname: null);
    final value = _profileCache()[mid.toString()];
    if (value is Map) {
      return (
        face: value['face'] as String?,
        uname: value['uname'] as String?,
      );
    }
    return (face: null, uname: null);
  }

  static Future<void> cacheAccountProfile(
    int mid, {
    String? face,
    String? uname,
  }) async {
    if (mid == 0) return;
    final key = mid.toString();
    final cache = _profileCache();
    final old = cache[key];
    final oldFace = old is Map ? old['face'] as String? : null;
    final oldUname = old is Map ? old['uname'] as String? : null;
    final newFace = face?.isNotEmpty == true ? face : oldFace;
    final newUname = uname?.isNotEmpty == true ? uname : oldUname;
    if (newFace == oldFace && newUname == oldUname) return;
    cache[key] = {'face': newFace, 'uname': newUname};
    await GStorage.setting.put(_profileCacheKey, cache);
  }

  /// 拉取并缓存指定账号的头像/昵称（用于账号切换弹窗）
  static Future<void> fetchAccountProfile(LoginAccount account) async {
    try {
      final res = await Request().get(
        Api.userInfo,
        options: Options(extra: {'account': account}),
      );
      final data = res.data;
      if (data is Map && data['code'] == 0) {
        final info = data['data'];
        if (info is Map && info['isLogin'] == true) {
          await cacheAccountProfile(
            (info['mid'] as num?)?.toInt() ?? account.mid,
            face: info['face'] as String?,
            uname: info['uname'] as String?,
          );
        }
      }
    } catch (_) {}
  }
}
