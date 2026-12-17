import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 记录是否真的发出了网络请求（用来证明守卫在本地就拒发了）
class _RecordingAdapter implements HttpClientAdapter {
  int fetchCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    fetchCount++;
    return ResponseBody.fromString('{"code":0}', 200);
  }

  @override
  void close({bool force = false}) {}
}

LoginAccount _emptyCsrfAccount() => LoginAccount(
  // 有 DedeUserID 但没有 bili_jct，等价于「cookie 已失效」
  BiliCookieJar.fromJson({'DedeUserID': '123'}),
  null,
  null,
  null,
  'buvid3',
);

void main() {
  late Directory tempDir;

  setUpAll(() async {
    // AccountManager 的静态字段会读 Pref（设置盒），必须先把 setting 盒打开
    tempDir = await Directory.systemTemp.createTemp('piliplus-csrf-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('空 csrf 的 POST 在本地被拒发，不会打到网络', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(AccountManager());

    final account = _emptyCsrfAccount();
    await expectLater(
      dio.post(
        'https://api.bilibili.com/x/v2/reply/add',
        data: {'csrf': '', 'message': 'hi'},
        options: Options(extra: {'account': account}),
      ),
      throwsA(
        isA<DioException>()
            .having((e) => e.error, 'error', isA<EmptyCsrfError>())
            .having((e) => e.type, 'type', DioExceptionType.cancel),
      ),
    );

    expect(adapter.fetchCount, 0);
  });

  test('有 csrf 的 POST 正常放行', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(AccountManager());

    final account = LoginAccount(
      BiliCookieJar.fromJson({'DedeUserID': '123', 'bili_jct': 'csrf'}),
      null,
      null,
      null,
      'buvid3',
    );
    final res = await dio.post(
      'https://api.bilibili.com/x/v2/reply/add',
      data: {'csrf': 'csrf'},
      options: Options(extra: {'account': account}),
    );

    expect(adapter.fetchCount, 1);
    expect(res.statusCode, 200);
  });

  test('不带 csrf 参数的 POST（app 端签名接口）不受影响', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(AccountManager());

    final res = await dio.post(
      'https://grpc.biliapi.net/bilibili.app.view.v1.View/View',
      data: {'aid': 1},
      options: Options(extra: {'account': _emptyCsrfAccount()}),
    );

    expect(adapter.fetchCount, 1);
    expect(res.statusCode, 200);
  });

  test('dioError 把空 csrf 拒发映射成未登录文案', () async {
    final message = await AccountManager.dioError(
      DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.cancel,
        error: const EmptyCsrfError(),
      ),
    );

    expect(message, contains('登录状态已失效'));
  });

  test('biliCSRF 为空串的 POST（logout）同样在本地被拒发', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(AccountManager());

    await expectLater(
      dio.post(
        'https://passport.bilibili.com/login/exit/v2',
        data: {'biliCSRF': ''},
        options: Options(extra: {'account': _emptyCsrfAccount()}),
      ),
      throwsA(
        isA<DioException>()
            .having((e) => e.error, 'error', isA<EmptyCsrfError>())
            .having((e) => e.type, 'type', DioExceptionType.cancel),
      ),
    );

    expect(adapter.fetchCount, 0);
  });
}
