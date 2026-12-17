import 'package:PiliPlus/grpc/url.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

LoginAccount _loginAccount(int mid) => LoginAccount(
  BiliCookieJar.fromJson({'DedeUserID': '$mid'}),
  'access-key-$mid',
  'refresh-$mid',
);

void main() {
  late LoginAccount mainAccount;
  late LoginAccount videoAccount;
  late LoginAccount heartbeatAccount;

  setUp(() {
    mainAccount = _loginAccount(100);
    videoAccount = _loginAccount(101);
    heartbeatAccount = _loginAccount(102);
    Accounts.accountMode
      ..[AccountType.main.index] = mainAccount
      ..[AccountType.video.index] = videoAccount
      ..[AccountType.heartbeat.index] = heartbeatAccount;
  });

  group('findAccount routes gRPC paths (path = appBaseUrl + GrpcUrl.*)', () {
    test('DmSegMobile (弹幕段) routes to video, not main', () {
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.dmSegMobile),
        same(videoAccount),
      );
    });

    test('Reply MainList (评论) routes to heartbeat', () {
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.mainList),
        same(heartbeatAccount),
      );
    });

    test('unregistered gRPC path still falls back to main', () {
      expect(
        AccountManager.findAccount(
          '${HttpString.appBaseUrl}/bilibili.unregistered.v1.Nope/Nope',
        ),
        same(mainAccount),
      );
    });

    test('existing HTTP routing is unchanged', () {
      expect(AccountManager.findAccount(Api.replyList), same(heartbeatAccount));
      expect(AccountManager.findAccount(Api.ugcUrl), same(videoAccount));
    });
  });

  test("Options.extra['account'] overrides the path-based routing", () {
    final options = RequestOptions(
      path: HttpString.appBaseUrl + GrpcUrl.dmSegMobile,
      method: 'POST',
      responseType: ResponseType.bytes,
      extra: {'account': const NoAccount()},
    );
    AccountManager().onRequest(options, RequestInterceptorHandler());
    expect(options.extra['account'], same(const NoAccount()));
  });
}
