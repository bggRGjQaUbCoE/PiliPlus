import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/config_archive.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

LoginAccount _account([
  Map<String, String> cookies = const {'DedeUserID': '123', 'bili_jct': 'csrf'},
  String? buvid,
]) => LoginAccount(
  BiliCookieJar.fromJson(cookies),
  'access-key',
  'refresh-token',
  null,
  buvid,
);

void _setCookie(LoginAccount account, String name, String value) =>
    account.cookieJar.domainCookies['bilibili.com']!['/']![name] =
        SerializableCookie(Cookie(name, value)..setBiliDomain());

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-lane-a-test-');
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    Accounts.account = await Hive.openBox<LoginAccount>('account');
  });

  setUp(() => Accounts.account.clear());

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('csrf 跟随 cookie jar 轮换，不再返回快照', () {
    final account = _account();
    expect(account.csrf, 'csrf');

    _setCookie(account, 'bili_jct', 'csrf-rotated');

    expect(account.csrf, 'csrf-rotated');
  });

  test('csrf cookie 缺失时返回空串而不崩溃', () {
    final account = _account({'DedeUserID': '123'});

    expect(account.csrf, '');
  });

  test('mid 与 x-bili-mid 随 DedeUserID 派生', () {
    final account = _account();
    expect(account.mid, 123);
    expect(account.headers['x-bili-mid'], '123');

    _setCookie(account, 'DedeUserID', '456');

    expect(account.mid, 456);
    expect(account.headers['x-bili-mid'], '456');
    // aurora eid 也必须跟着换，不能停留在旧 mid
    expect(account.headers['x-bili-aurora-eid'], isNot(''));
  });

  test('DedeUserID 缺失时 mid 退化为 0 且不抛异常', () {
    final account = _account();

    account.cookieJar.domainCookies['bilibili.com']!['/']!
      ..remove('DedeUserID')
      ..remove('bili_jct');

    expect(account.mid, 0);
    expect(account.headers.containsKey('x-bili-mid'), isFalse);
    expect(account.headers.containsKey('x-bili-aurora-eid'), isFalse);
    expect(account.csrf, '');
  });

  test('cookie 被清空后仍用上次读到的 mid 作为 box key', () async {
    // box 写入会经 adapter 调 toJson（读 buvid），显式传入以免初始化匿名账号
    final account = _account(
      const {'DedeUserID': '123', 'bili_jct': 'csrf'},
      'buvid3',
    );
    await account.onChange();
    expect(Accounts.account.containsKey('123'), isTrue);

    await account.cookieJar.deleteAll();
    await account.onChange();

    // 不允许写入空 key（否则下次启动会多出一个空账号）
    expect(Accounts.account.keys.toList(), ['123']);
    expect(Accounts.account.containsKey(''), isFalse);
  });

  test('toJson 语义不变，且不带 mid 派生值', () {
    // 显式传入 buvid，避免测试里初始化匿名账号（会走网络）
    final account = _account(const {'DedeUserID': '123', 'bili_jct': 'csrf'}, 'buvid3');
    final json = account.toJson()!;

    expect(json['accessKey'], 'access-key');
    expect(json['refresh'], 'refresh-token');
    expect(json['buvid'], 'buvid3');
    expect(json['cookies'], containsPair('DedeUserID', '123'));
    expect(json['cookies'], containsPair('bili_jct', 'csrf'));
    expect(json.containsKey('mid'), isFalse);
  });

  test('导出入口的凭据判定能识别 box 里的登录账号', () async {
    // export_import.dart 传给 ConfigArchive.containsCredentials 的是
    // jsonDecode(jsonEncode(Accounts.account.toMap()))，这里钉住这个数据形态
    final account = LoginAccount(
      BiliCookieJar.fromJson(const {'DedeUserID': '123', 'SESSDATA': 'sess'}),
      null,
      null,
      null,
      'buvid3',
    );
    await Accounts.account.put('123', account);

    final exported = jsonDecode(jsonEncode(Accounts.account.toMap()));

    expect(ConfigArchive.containsCredentials(exported), isTrue);
  });

  test('只有匿名 cookie 的账号不会被判定为含凭据', () async {
    final account = LoginAccount(
      BiliCookieJar.fromJson(const {'DedeUserID': '123'}),
      null,
      null,
      null,
      'buvid3',
    );
    await Accounts.account.put('123', account);

    final exported = jsonDecode(jsonEncode(Accounts.account.toMap()));

    expect(ConfigArchive.containsCredentials(exported), isFalse);
  });
}
