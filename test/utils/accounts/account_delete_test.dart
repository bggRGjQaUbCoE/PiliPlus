import 'dart:io';

import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-delete-test-');
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    Accounts.account = await Hive.openBox<LoginAccount>('account');
  });

  setUp(() => Accounts.account.clear());

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('delete() 先取 key 再清 jar，从未读过 mid 的账号也会从 box 移除', () async {
    // 显式传 buvid：写 box 会经 adapter 调 toJson，避免初始化匿名账号
    final account = LoginAccount(
      BiliCookieJar.fromJson(const {'DedeUserID': '123', 'bili_jct': 'csrf'}),
      'access-key',
      null,
      null,
      'buvid3',
    );
    // 直接落盘，不经过任何会读 mid/csrf/headers 的路径（模拟刚启动、尚未发请求的账号）
    await Accounts.account.put('123', account);
    expect(Accounts.account.containsKey('123'), isTrue);

    await account.delete();

    // 旧实现里 deleteAll() 会同步清空 cookie，第二个参数才求值 → key 退化为空串，
    // box 里的 '123' 静默残留，账号“删了还在”
    expect(Accounts.account.containsKey('123'), isFalse);
    expect(Accounts.account.isEmpty, isTrue);
  });
}
