import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';

/// F13 现状钉住：登录账号的 cookie jar 恒为 `ignoreExpires: true`
/// （`BiliCookieJar.fromJson` / `fromList`），过期 cookie 依然随请求发出，
/// 也不会在保存响应时被丢弃 ⇒ 本仓没有任何「本地过期 ⇒ 引导重登」的路径。
/// 本轮**不改行为**，只把现状钉住，避免有人以为是「已修」。
void main() {
  final uri = Uri.parse('https://api.bilibili.com/x/test');

  Cookie expiredSessdata() => Cookie('SESSDATA', 'stale-sessdata')
    ..setBiliDomain()
    ..expires = DateTime.now().subtract(const Duration(days: 1));

  test('阴性对照：默认 jar（ignoreExpires=false）会过滤掉过期 cookie', () async {
    final strictJar = DefaultCookieJar()
      ..domainCookies['bilibili.com'] = {
        '/': {'SESSDATA': SerializableCookie(expiredSessdata())},
      };

    expect(strictJar.ignoreExpires, isFalse);
    expect(await strictJar.loadForRequest(uri), isEmpty);
  });

  test('现状：BiliCookieJar 恢复的 jar 忽略过期，过期 cookie 照样发出', () async {
    final jar = BiliCookieJar.fromJson(const {'DedeUserID': '123'});
    expect(jar.ignoreExpires, isTrue);

    // 持久化格式只有 name→value，重启后 expires 已经完全丢失
    expect(
      jar.domainCookies['bilibili.com']!['/']!['DedeUserID']!.cookie.expires,
      isNull,
    );

    jar.domainCookies['bilibili.com']!['/']!['SESSDATA'] = SerializableCookie(
      expiredSessdata(),
    );

    final sent = await jar.loadForRequest(uri);
    expect(sent.map((i) => i.name), contains('SESSDATA'));
  });

  test('现状：保存响应时过期 cookie 也不会被丢弃', () async {
    final jar = BiliCookieJar.fromList(const []);

    await jar.saveFromResponse(uri, [expiredSessdata()]);

    expect(
      jar.domainCookies['bilibili.com']!['/']!.containsKey('SESSDATA'),
      isTrue,
    );
    expect(await jar.loadForRequest(uri), hasLength(1));
  });
}
