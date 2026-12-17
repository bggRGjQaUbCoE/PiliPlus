import 'package:PiliPlus/http/login.dart';
import 'package:flutter_test/flutter_test.dart';

/// F12：`LoginHttp.headers` 曾把 buvid 烘进 `static final` 表，匿名 buvid 换新后
/// 短信/密码/扫码登录整段会话都带旧 buvid。
void main() {
  test('headers 按请求时读取 buvid，不返回旧快照', () {
    expect(LoginHttp.headersFor('old-buvid')['buvid'], 'old-buvid');
    expect(LoginHttp.headersFor('new-buvid')['buvid'], 'new-buvid');
    // 换 buvid 不能就地改写已经交给请求的那张表
    expect(LoginHttp.headersFor('old-buvid')['buvid'], 'old-buvid');
  });

  test('buvid 不变时复用同一张表，不每次重建', () {
    final first = LoginHttp.headersFor('stable-buvid');
    expect(identical(LoginHttp.headersFor('stable-buvid'), first), isTrue);
    final rotated = LoginHttp.headersFor('rotated-buvid');
    expect(identical(rotated, first), isFalse);
    // 重建后固定字段仍在（防止只塞了 buvid）
    expect(rotated, containsPair('env', 'prod'));
    expect(rotated, containsPair('app-key', 'android_hd'));
    expect(
      rotated['content-type'],
      'application/x-www-form-urlencoded; charset=utf-8',
    );
    expect(rotated.keys, unorderedEquals([...first.keys]));
  });
}
