import 'dart:io';

import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// F15：`AnonymousAccount` 是单例，所有匿名槽位共用同一个 jar。
/// 旧实现把「删除当前匿名账号」和「重置全局匿名态」压在同一个 `delete()` 里：
/// 任何一次删除都会清空全局匿名 jar 并用服务端新 buvid 换掉设备指纹。
void main() {
  late Directory tempDir;

  /// 记录「服务端换 buvid」被调用了几次，并写一个只有真拉取才会出现的 cookie
  var fetchCalls = 0;

  Map<String, SerializableCookie> anonymousCookies() =>
      AnonymousAccount().cookieJar.domainCookies['bilibili.com']!['/']!;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-anonymous-reset-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    Accounts.account = await Hive.openBox<LoginAccount>('account');
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  setUp(() {
    fetchCalls = 0;
    AnonymousAccount.fetchBuvid = (account) async {
      fetchCalls++;
      (account.cookieJar.domainCookies['bilibili.com'] ??= {'/': {}})['/']!
        ..['b_nut'] = SerializableCookie(
          Cookie('b_nut', 'server-bnut')..setBiliDomain(),
        )
        ..['buvid4'] = SerializableCookie(
          Cookie('buvid4', 'server-buvid4')..setBiliDomain(),
        );
    };
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('delete() 只删当前匿名账号：清 cookie，不换全局 buvid/fawkes', () async {
    final account = AnonymousAccount();
    await account.cookieJar.saveFromResponse(uri(), [
      Cookie('SESSDATA', 'stale-sessdata')..setBiliDomain(),
    ]);
    anonymousCookies()['buvid3'] = SerializableCookie(
      Cookie('buvid3', 'old-buvid3')..setBiliDomain(),
    );
    final buvidBefore = account.buvid;
    final fawkesBefore = account.grpcHeaders['x-bili-fawkes-req-bin'];
    fetchCalls = 0;

    await account.delete();

    expect(fetchCalls, 0, reason: '窄语义不应发请求换 buvid');
    expect(account.buvid, buvidBefore, reason: '全局 buvid 不该被动到');
    expect(account.grpcHeaders['x-bili-fawkes-req-bin'], fawkesBefore);
    // 账号级 cookie 被清空，只留本地补的 buvid3
    expect(anonymousCookies().containsKey('SESSDATA'), isFalse);
    expect(anonymousCookies()['buvid3']!.cookie.value, isNot('old-buvid3'));
    expect(anonymousCookies().containsKey('buvid4'), isFalse);
  });

  test('resetGlobalState() 是全量重置：清 jar + 服务端换 buvid + 换 fawkes', () async {
    final account = AnonymousAccount();
    anonymousCookies()['buvid3'] = SerializableCookie(
      Cookie('buvid3', 'old-buvid3')..setBiliDomain(),
    );
    final fawkesBefore = account.grpcHeaders['x-bili-fawkes-req-bin'];
    fetchCalls = 0;

    await account.resetGlobalState();

    expect(fetchCalls, 1, reason: '全量重置必须重新拉服务端 buvid');
    expect(account.grpcHeaders['x-bili-fawkes-req-bin'], isNot(fawkesBefore));
    expect(anonymousCookies()['buvid4']!.cookie.value, 'server-buvid4');
  });

  test('Accounts.clear() 仍走全量重置，不会被接回窄语义', () async {
    final anonymous = AnonymousAccount();
    await Accounts.account.put(
      '123',
      LoginAccount(
        BiliCookieJar.fromJson(const {'DedeUserID': '123', 'bili_jct': 'csrf'}),
        'access-key',
        null,
        null,
        'buvid3',
      ),
    );
    final fawkesBefore = anonymous.grpcHeaders['x-bili-fawkes-req-bin'];
    fetchCalls = 0;

    await Accounts.clear();

    expect(Accounts.account.isEmpty, isTrue);
    expect(fetchCalls, 1, reason: '「清空全部账号」要换 buvid');
    expect(anonymous.grpcHeaders['x-bili-fawkes-req-bin'], isNot(fawkesBefore));
  });
}

Uri uri() => Uri.parse('https://api.bilibili.com/x/test');
