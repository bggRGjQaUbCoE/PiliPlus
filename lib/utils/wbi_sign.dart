// Wbi签名 用于生成 REST API 请求中的 w_rid 和 wts 字段
// https://github.com/SocialSisterYi/bilibili-API-collect/blob/master/docs/misc/sign/wbi.md
// import md5 from 'md5'
// import axios from 'axios'
import 'dart:async';
import 'dart:convert';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:hive_ce/hive.dart';

/// mixinKey 及其写入日期的存储；时间戳为毫秒时间戳（兼容旧缓存）。
abstract class WbiKeyStore {
  int? get timestamp;
  String? get mixinKey;
  Future<void> write(String mixinKey, int timestamp);
  Future<void> clear();
}

class HiveWbiKeyStore implements WbiKeyStore {
  const HiveWbiKeyStore();

  Box get _box => GStorage.localCache;

  @override
  int? get timestamp => _box.get(LocalCacheKey.timeStamp) as int?;

  @override
  String? get mixinKey => _box.get(LocalCacheKey.mixinKey) as String?;

  @override
  Future<void> write(String mixinKey, int timestamp) async {
    await _box.put(LocalCacheKey.mixinKey, mixinKey);
    await _box.put(LocalCacheKey.timeStamp, timestamp);
  }

  @override
  Future<void> clear() async {
    await _box.delete(LocalCacheKey.mixinKey);
    await _box.delete(LocalCacheKey.timeStamp);
  }
}

/// wbi 密钥在「作废并重取一次」之后仍然拿不到。
///
/// 只在 [WbiSign] 的**出口侧**使用（`Request` 命中 -352 后重新取 key 的路径）：
/// 30 个 `makSign` 调用点都在实参求值阶段 `await`，从那里抛出会绕过
/// `Request` 的统一出口、直接变成业务函数 Future 的未捕获异常（UI 无 try/catch），
/// 所以 `makSign` 本身仍保持 fail-soft。
class WbiKeyUnavailable implements Exception {
  const WbiKeyUnavailable();

  @override
  String toString() => 'WbiKeyUnavailable: wbi 密钥获取失败';
}

abstract final class WbiSign {
  static final RegExp _chrFilter = RegExp(r"[!\'\(\)\*]");
  static const _mixinKeyEncTab = <int>[
    46,
    47,
    18,
    2,
    53,
    8,
    23,
    32,
    15,
    50,
    10,
    31,
    58,
    3,
    45,
    35,
    27,
    43,
    5,
    49,
    33,
    9,
    42,
    19,
    29,
    28,
    14,
    39,
    12,
    38,
    41,
    13,
  ];

  static Future<String>? _future;

  @visibleForTesting
  static WbiKeyStore store = const HiveWbiKeyStore();

  @visibleForTesting
  static Future<String> Function() fetchKeys = _fetchKeysFromApi;

  /// 「作废并重取一次」之后仍为空 key 的签名次数。
  /// 非零说明当前网络/登录态让 wbi 接口持续失败，出口的重放是唯一兜底。
  @visibleForTesting
  static int unavailableSignCount = 0;

  /// 取 key 失败后的退避窗口。窗口内 [getWbiKeys] 不再发起取 key 请求：
  /// 断网时每个请求都打一次 `Api.userInfo` 只会放大故障，而窗口内的签名
  /// 本来就注定被 -352 拒绝（fail-soft 语义不变）。测试会临时缩短它。
  @visibleForTesting
  static Duration refetchBackoff = const Duration(seconds: 30);

  /// 上一次「作废并重取」仍失败（或退避期内本次仍无可用 key）的时刻。
  static DateTime? _lastKeyFailureAt;

  @visibleForTesting
  static void resetBackoffForTest() => _lastKeyFailureAt = null;

  static bool _inBackoff(DateTime now) {
    final at = _lastKeyFailureAt;
    return at != null && now.difference(at) < refetchBackoff;
  }

  /// 完整日期（yyyy-MM-dd）相同才视为新鲜：跨月同号不复用。
  @visibleForTesting
  static bool isFresh(int cachedMillis, DateTime now) {
    final cached = DateTime.fromMillisecondsSinceEpoch(cachedMillis);
    return cached.year == now.year &&
        cached.month == now.month &&
        cached.day == now.day;
  }

  /// 使缓存与单飞 Future 失效，下次 [getWbiKeys] 会重新拉取。
  /// 生产调用方：`Request` 的统一出口在 wbi 请求命中 -352 时作废旧 key。
  static Future<void> invalidate() async {
    _future = null;
    await store.clear();
  }

  // 对 imgKey 和 subKey 进行字符顺序打乱编码
  static String getMixinKey(String orig) {
    return String.fromCharCodes(_mixinKeyEncTab.map(orig.codeUnitAt));
  }

  // 为请求参数进行 wbi 签名
  static void encWbi(Map<String, Object> params, String mixinKey) {
    params['wts'] = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    // 按照 key 重排参数
    final List<String> keys = params.keys.toList()..sort();
    final queryStr = keys
        .map(
          (i) =>
              '${Uri.encodeComponent(i)}=${Uri.encodeComponent(params[i].toString().replaceAll(_chrFilter, ''))}',
        )
        .join('&');
    params['w_rid'] = md5
        .convert(utf8.encode(queryStr + mixinKey))
        .toString(); // 计算 w_rid
  }

  static Future<String> _fetchKeysFromApi() async {
    final resp = await Request().get(Api.userInfo);
    final wbiUrls = resp.data['data']['wbi_img'];

    return getMixinKey(
      Utils.getFileName(wbiUrls['img_url'], fileExt: false) +
          Utils.getFileName(wbiUrls['sub_url'], fileExt: false),
    );
  }

  static FutureOr<String> getWbiKeys() {
    final now = DateTime.now();
    final cachedMixinKey = store.mixinKey;
    final cachedTimestamp = store.timestamp;
    if (cachedMixinKey != null &&
        cachedMixinKey.isNotEmpty &&
        cachedTimestamp != null &&
        isFresh(cachedTimestamp, now)) {
      return cachedMixinKey;
    }
    if (_inBackoff(now)) {
      return '';
    }
    final pending = _future;
    if (pending != null) {
      return pending;
    }
    final future = _load(now);
    _future = future;
    _resetFutureWhenDone(future);
    return future;
  }

  static Future<String> _load(DateTime now) async {
    try {
      final mixinKey = await fetchKeys();
      if (mixinKey.isEmpty) {
        // 失败不缓存空值，也不写时间戳
        return '';
      }
      await store.write(mixinKey, now.millisecondsSinceEpoch);
      _lastKeyFailureAt = null;
      return mixinKey;
    } catch (_) {
      // 失败不写时间戳、不缓存；下次调用重新拉取
      return '';
    }
  }

  static void _resetFutureWhenDone(Future<String> future) {
    void reset() {
      if (identical(_future, future)) {
        _future = null;
      }
    }

    future.then((_) => reset(), onError: (_, _) => reset());
  }

  static Future<Map<String, Object>> makSign(
    Map<String, Object> params,
  ) async {
    // params 为需要加密的请求参数
    var mixinKey = await getWbiKeys();
    if (mixinKey.isEmpty) {
      // 空 key 先自愈一次：作废缓存与单飞 Future 后重取，避免「本次注定 -352」。
      // 退避窗口内 `getWbiKeys` 自己就不会发请求，`invalidate()` 也无事可做。
      await invalidate();
      mixinKey = await getWbiKeys();
      if (mixinKey.isEmpty) {
        // 仍拿不到：保持 fail-soft（历史语义：照签、照发），由 `Request` 出口的
        // -352 重放闭环兜底；这里只留观测点，绝不抛异常给 UI。
        // 只在**不在退避中**时重新计时：持续有 wbi 请求时不能每次都刷新窗口，
        // 否则窗口会自滑动、网络恢复后永远取不到 key（REVIEW-B6 P1）。
        if (!_inBackoff(DateTime.now())) {
          _lastKeyFailureAt = DateTime.now();
        }
        unavailableSignCount++;
        debugPrint(
          'WbiSign: wbi 密钥不可用（${refetchBackoff.inSeconds}s 内不再重取），'
          '本次签名注定被 -352 拒绝',
        );
      }
    }
    encWbi(params, mixinKey);
    return params;
  }
}
