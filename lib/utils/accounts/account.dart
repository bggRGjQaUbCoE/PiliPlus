import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/grpc_headers.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart' show Options;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:hive_ce/hive.dart';

sealed class Account {
  Map<String, dynamic>? toJson() => null;

  Future<void>? onChange() => null;

  Set<AccountType> get type => const {};

  bool get activated => false;

  set activated(bool value) => throw UnimplementedError();

  String? get accessKey => throw UnimplementedError();

  DefaultCookieJar get cookieJar => throw UnimplementedError();

  String get csrf => throw UnimplementedError();

  Future<void> delete() => throw UnimplementedError();

  Map<String, String> get headers => throw UnimplementedError();

  Map<String, String> get grpcHeaders => throw UnimplementedError();

  bool get isLogin => throw UnimplementedError();

  int get mid => throw UnimplementedError();

  String? get refresh => throw UnimplementedError();

  set buvid(String value) => throw UnimplementedError();
  String get buvid => throw UnimplementedError();

  const Account();
}

@HiveType(typeId: 9)
class LoginAccount extends Account {
  @override
  final bool isLogin = true;
  @override
  @HiveField(0)
  final DefaultCookieJar cookieJar;
  @override
  @HiveField(1)
  final String? accessKey;
  @override
  @HiveField(2)
  final String? refresh;
  @override
  @HiveField(3)
  final Set<AccountType> type;

  late String _buvid = AnonymousAccount()._buvid;
  @override
  @HiveField(4)
  String get buvid => _buvid;
  @override
  set buvid(String value) {
    if (_buvid == value) return;
    _buvid = value;
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
    onChange();
  }

  @override
  bool activated = false;

  /// 未登录/凭据缺失时返回 0，不再抛 [FormatException]
  @override
  int get mid => int.tryParse(_midStr) ?? 0;

  @override
  Map<String, String> get headers => {
    ...Constants.baseHeaders,
    // mid 为 0 表示 cookie 里已没有 DedeUserID，此时不能伪造 x-bili-mid: '0'
    if (mid != 0) ...{
      'x-bili-mid': _midStr,
      'x-bili-aurora-eid': IdUtils.genAuroraEid(mid),
    },
  };

  @override
  late final Map<String, String> grpcHeaders = GrpcHeaders.newHeaders(this);

  /// cookie 刷新后 bili_jct 会轮换，必须每次从 cookie jar 派生；缺失时返回空串
  @override
  String get csrf => _cookieValue('bili_jct') ?? '';

  bool _hasDelete = false;

  @override
  Future<void> delete() {
    _hasDelete = true;
    // 必须先求 key：BiliCookieJar.deleteAll() 会同步清空 domainCookies，
    // 之后再读 _midStr 会退化为空串，box 里就删不到任何条目（账号“删了还在”）
    final key = _midStr;
    return Future.wait([
      cookieJar.deleteAll(),
      if (key.isNotEmpty) _box.delete(key),
    ]);
  }

  @override
  Future<void>? onChange() {
    if (_hasDelete) return null;
    final midStr = _midStr;
    // 没有 DedeUserID 就没有可用 key，写入空 key 会在下次启动伪造一个空账号
    if (midStr.isEmpty) return null;
    return _box.put(midStr, this);
  }

  /// 读取 `bilibili.com` 根路径下的 cookie 值，缺失返回 null
  String? _cookieValue(String name) =>
      cookieJar.domainCookies['bilibili.com']?['/']?[name]?.cookie.value;

  @override
  Map<String, dynamic>? toJson() => {
    'cookies': cookieJar.toJson(),
    'accessKey': accessKey,
    'refresh': refresh,
    'buvid': buvid,
    'type': type.map((i) => i.index).toList(),
  };

  /// 最近一次读到的 DedeUserID，cookie 缺失时兜底，保证 box key 稳定（不写入空 key）
  String? _lastMidStr;

  /// DedeUserID 派生值：cookie 刷新后跟随更新，缺失时退化为上次读到的值/空串
  String get _midStr {
    if (_cookieValue('DedeUserID') case final mid? when mid.isNotEmpty) {
      return _lastMidStr = mid;
    }
    return _lastMidStr ?? '';
  }

  late final Box<LoginAccount> _box = Accounts.account;

  LoginAccount(
    this.cookieJar,
    this.accessKey,
    this.refresh, [
    Set<AccountType>? type,
    String? buvid,
  ]) : type = type ?? {} {
    if (buvid != null) _buvid = buvid;
    cookieJar.setBuvid3();
  }

  factory LoginAccount.fromJson(Map json) => LoginAccount(
    BiliCookieJar.fromJson(json['cookies']),
    json['accessKey'],
    json['refresh'],
    (json['type'] as Iterable?)?.map((i) => AccountType.values[i]).toSet(),
    json['buvid'],
  );

  @override
  int get hashCode => mid.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is LoginAccount && mid == other.mid);
}

class AnonymousAccount extends Account {
  @override
  final bool isLogin = false;
  @override
  final DefaultCookieJar cookieJar = DefaultCookieJar();
  @override
  final String? accessKey = null;
  @override
  final String? refresh = null;
  @override
  final Set<AccountType> type = {};
  @override
  final int mid = 0;
  @override
  final String csrf = '';
  @override
  final Map<String, String> headers = Constants.baseHeaders;

  @override
  late final Map<String, String> grpcHeaders = GrpcHeaders.newHeaders(this);

  @override
  bool activated = true;

  late String _buvid = Pref.buvid;
  @override
  String get buvid => _buvid;
  @override
  set buvid(String value) {
    if (_buvid == value) return;
    _buvid = value;
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
    GStorage.setting.put(SettingBoxKey.buvid, value);
  }

  /// 删除**当前匿名账号**：只清空本账号的 cookie 身份，buvid 与 fawkes 保持不变。
  ///
  /// 不动 buvid/fawkes 是刻意的：换设备指纹会让已经发出的请求和其他匿名槽位
  /// 跟着失效，那属于 [resetGlobalState] 的职责。已知调用点：
  /// `LoginController.setAccount()`（登录成功后丢掉匿名 cookie）。
  @override
  Future<void> delete() async {
    await cookieJar.deleteAll();
    // 清空后本地补一个 buvid3，保证下一个请求仍有 device cookie（不发请求）
    cookieJar.setBuvid3();
  }

  /// 重置**全局匿名态**：清空 cookie 并用服务端下发的新 buvid 重建，同时换 fawkes。
  /// 已知调用点：`Accounts.clear()`（清空全部账号）。
  Future<void> resetGlobalState() {
    grpcHeaders['x-bili-fawkes-req-bin'] = GrpcHeaders.fawkes;
    return cookieJar.deleteAll().whenComplete(() => fetchBuvid(this));
  }

  static final _instance = AnonymousAccount._();

  AnonymousAccount._() {
    fetchBuvid(this);
  }

  /// 服务端 buvid 拉取（`/x/frontend/finger/spi`）。
  ///
  /// 做成静态可替换是为了让匿名态的单测覆盖「发请求换 buvid」与否，
  /// 而不在单测里真打网络。
  @visibleForTesting
  static Future<void> Function(AnonymousAccount account) fetchBuvid =
      _fetchBuvid;

  static Future<void> _fetchBuvid(AnonymousAccount account) async {
    final cookieJar = account.cookieJar;
    try {
      final res = await Request().get(
        '/x/frontend/finger/spi',
        options: Options(extra: {'account': const NoAccount()}),
      );
      final resData = res.data;
      if (resData['code'] == 0) {
        final data = resData['data'];
        final String b3 = data['b_3'];
        final String b4 = data['b_4'];
        final bnut = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
        (cookieJar.domainCookies['bilibili.com'] ??= {
            '/': {},
          })['/']!
          ..['buvid3'] = SerializableCookie(
            Cookie('buvid3', b3)..setBiliDomain(),
          )
          ..['b_nut'] = SerializableCookie(
            Cookie('b_nut', bnut)..setBiliDomain(),
          )
          ..['buvid4'] = SerializableCookie(
            Cookie('buvid4', b4)..setBiliDomain(),
          );
      } else {
        throw resData;
      }
    } catch (_) {
      cookieJar.setBuvid3();
    }
  }

  factory AnonymousAccount() => _instance;

  @override
  int get hashCode => cookieJar.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnonymousAccount && cookieJar == other.cookieJar);
}

extension BiliCookie on Cookie {
  void setBiliDomain([String domain = '.bilibili.com']) {
    this.domain = domain;
    httpOnly = false;
    path = '/';
  }
}

extension BiliCookieJar on DefaultCookieJar {
  Map<String, String> toJson() {
    final cookies = domainCookies['bilibili.com']?['/'] ?? const {};
    return {for (final i in cookies.values) i.cookie.name: i.cookie.value};
  }

  List<Cookie> toList() =>
      domainCookies['bilibili.com']?['/']?.entries
          .map((i) => i.value.cookie)
          .toList() ??
      [];

  void setBuvid3() {
    (domainCookies['bilibili.com'] ??= {
      '/': {},
    })['/']!['buvid3'] ??= SerializableCookie(
      Cookie('buvid3', IdUtils.genBuvid3())..setBiliDomain(),
    );
  }

  static DefaultCookieJar fromJson(Map json) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in json.entries)
              i.key: SerializableCookie(
                Cookie(i.key, i.value)..setBiliDomain(),
              ),
          },
        };

  static DefaultCookieJar fromList(List cookies) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in cookies)
              i['name']!: SerializableCookie(
                Cookie(i['name']!, i['value']!)..setBiliDomain(),
              ),
          },
        };
}

final class NoAccount extends Account {
  const NoAccount();
}
