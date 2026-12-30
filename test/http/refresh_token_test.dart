import 'dart:io' show Directory;

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/refresh.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/src/dio_mixin.dart';
import 'package:dio/src/options.dart';
import 'package:dio/src/response.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

LoginAccount _account() => LoginAccount(
  cookieJar: BiliCookieJar.fromJson({
    'DedeUserID': '123',
    'bili_jct': 'csrf',
  }),
  accessKey: 'access-key',
  refresh: 'refresh-token',
);

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-account-test-');
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
    Accounts.account = await Hive.openBox<LoginAccount>('account');
    Request();
  });

  setUp(() => Accounts.account.clear());

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('pass account', () async {
    final account = _account();
    Request.dio.interceptors
      ..clear()
      ..add(_Interceptor());

    final res1 = await RefreshHttp.oauthInfo(account);
    final option1 = res1.data['options'] as RequestOptions;
    expect(option1.extra['account'], account);
    expect(option1.queryParameters['access_key'], account.accessKey);

    final res2 = await RefreshHttp.refreshToken(account);
    final option2 = res2.data['options'] as RequestOptions;
    expect(option2.extra['account'], account);
    expect(option2.queryParameters['access_key'], account.accessKey);
    expect(option2.queryParameters['refresh_token'], account.refresh);

    const session = 'session';
    final res3 = await RefreshHttp.confirmRefresh(account, session: session);
    final option3 = res3.data['data']['options'] as RequestOptions;
    expect(option3.extra['account'], account);
    expect(option3.queryParameters['access_key'], account.accessKey);
    expect(option3.queryParameters['refresh_token'], account.refresh);
    expect(option3.queryParameters['mid'], account.mid);
    expect(option3.queryParameters['session'], session);
  });
}

class _Interceptor extends Interceptor {
  _Interceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    return handler.resolve(
      Response(
        data: {
          'code': 0,
          'data': {'options': options},
        },
        statusCode: 200,
        requestOptions: options,
      ),
    );
  }
}
