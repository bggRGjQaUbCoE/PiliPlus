import 'dart:convert';

import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// 独立重算 `w_rid`（签名体 = 除 `w_rid` 外的键按字典序拼成的 query）。
String _rid(Map<String, Object> params, String mixinKey) {
  final keys = params.keys.where((key) => key != 'w_rid').toList()..sort();
  final queryStr = keys
      .map(
        (key) =>
            '${Uri.encodeComponent(key)}=${Uri.encodeComponent(params[key].toString())}',
      )
      .join('&');
  return md5.convert(utf8.encode(queryStr + mixinKey)).toString();
}

/// 最小 key store：退避测试不关心 key 内容，只关心「有没有去打取 key 接口」。
class _Store implements WbiKeyStore {
  @override
  int? timestamp;
  @override
  String? mixinKey;
  int writes = 0;

  @override
  Future<void> write(String mixinKey, int timestamp) async {
    this.mixinKey = mixinKey;
    this.timestamp = timestamp;
    writes++;
  }

  @override
  Future<void> clear() async {
    mixinKey = null;
    timestamp = null;
  }
}

/// 计数版 `fetchKeys`：返回脚本第 i 项，超出则重复最后一项。
class _Keys {
  _Keys(this.script);
  final List<String> script;
  int calls = 0;

  Future<String> call() async {
    final i = calls++;
    return i < script.length ? script[i] : script.last;
  }
}

void main() {
  late _Store store;
  late Duration originalBackoff;

  setUp(() async {
    store = _Store();
    WbiSign.store = store;
    WbiSign.unavailableSignCount = 0;
    WbiSign.resetBackoffForTest();
    originalBackoff = WbiSign.refetchBackoff;
    await WbiSign.invalidate();
  });

  tearDown(() {
    WbiSign.refetchBackoff = originalBackoff;
    WbiSign.resetBackoffForTest();
  });

  group('取 key 失败退避 30s', () {
    test('首次失败仍自愈一次（共取 2 次）并开启退避', () async {
      final keys = _Keys(['', '']);
      WbiSign.fetchKeys = keys.call;

      final params = await WbiSign.makSign({'a': 1});

      expect(keys.calls, 2, reason: '首次空 key 仍作废并重取一次');
      expect(WbiSign.unavailableSignCount, 1);
      expect(params['w_rid'], _rid(params, ''), reason: 'fail-soft：照签');
    });

    test('退避窗口内的后续 makSign 一次都不取 key', () async {
      final keys = _Keys(['', '']);
      WbiSign.fetchKeys = keys.call;

      await WbiSign.makSign({'a': 1});
      expect(keys.calls, 2);

      // 断网期间同一个 wbi 接口被反复调用：不得每次都打 Api.userInfo。
      final second = await WbiSign.makSign({'a': 2});
      final third = await WbiSign.makSign({'a': 3});

      expect(keys.calls, 2, reason: '窗口内不再取 key（也没有 invalidate 重取）');
      expect(WbiSign.unavailableSignCount, 3, reason: '每次都记一次注定 -352 的签名');
      expect(second['w_rid'], isNotNull);
      expect(third['w_rid'], isNotNull);
    });

    test('窗口过期后恢复自愈，取成功即清标记', () async {
      WbiSign.fetchKeys = _Keys(['', '']).call;
      await WbiSign.makSign({'a': 1});
      expect(WbiSign.unavailableSignCount, 1);

      // 模拟「上次失败已超过 30s」：只缩窗口，不改标记写入逻辑。
      WbiSign.refetchBackoff = Duration.zero;
      final recoveredKeys = _Keys(['KEY_OK']);
      WbiSign.fetchKeys = recoveredKeys.call;
      final recovered = await WbiSign.makSign({'a': 2});

      expect(recoveredKeys.calls, 1, reason: '窗口过期后重新取 key');
      expect(recovered['w_rid'], _rid(recovered, 'KEY_OK'));
      expect(WbiSign.unavailableSignCount, 1, reason: '恢复成功不再计失败');

      // 标记已被清：即使窗口恢复成 30s，下一条也已不在退避中。
      WbiSign.refetchBackoff = originalBackoff;
      await WbiSign.invalidate(); // 模拟 key 又不可用：缓存不得挡住自愈重取
      final nextKeys = _Keys(['', 'KEY_AFTER']);
      WbiSign.fetchKeys = nextKeys.call;
      final next = await WbiSign.makSign({'a': 3});
      expect(nextKeys.calls, 2, reason: '不在退避 ⇒ 照常自愈重取');
      expect(next['w_rid'], _rid(next, 'KEY_AFTER'));
    });

    test('持续请求不得把退避窗口自滑动（REVIEW-B6 P1）', () async {
      WbiSign.refetchBackoff = const Duration(milliseconds: 200);
      // 前两次取 key 失败（首次自愈 = 2 次），第三次起恢复。
      final keys = _Keys(['', '', 'KEY_OK']);
      WbiSign.fetchKeys = keys.call;

      await WbiSign.makSign({'a': 1});
      expect(keys.calls, 2);

      // 每 50ms 打一发 makSign，持续 ~600ms：窗口必须从**第一次**失败起算，
      // 200ms 后重新取 key 并恢复；若每次都刷新窗口（旧写法）则永不自愈。
      Map<String, Object>? recovered;
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final params = await WbiSign.makSign({'a': 100 + i});
        if (params['w_rid'] == _rid(params, 'KEY_OK')) {
          recovered = params;
          break;
        }
      }

      expect(keys.calls, greaterThanOrEqualTo(3), reason: '退避窗口不得自滑动');
      expect(recovered, isNotNull, reason: '网络恢复后必须在窗口过期时重新取 key');
    });

    test('退避不遮挡已缓存的新鲜 key', () async {      final keys = _Keys(['', '']);
      WbiSign.fetchKeys = keys.call;
      await WbiSign.makSign({'a': 1});
      expect(keys.calls, 2);

      // 缓存里另有一把当天新鲜的 key：缓存优先于退避，不得因退避丢掉可用 key。
      store
        ..mixinKey = 'CACHED_KEY'
        ..timestamp = DateTime.now().millisecondsSinceEpoch;
      final params = await WbiSign.makSign({'a': 2});

      expect(keys.calls, 2, reason: '退避期内不得再取 key');
      expect(params['w_rid'], _rid(params, 'CACHED_KEY'));
      expect(store.mixinKey, 'CACHED_KEY');
    });

    test('取 key 成功路径不进入退避', () async {
      final keys = _Keys(['KEY_A']);
      WbiSign.fetchKeys = keys.call;

      await WbiSign.makSign({'a': 1});
      await WbiSign.makSign({'a': 2});

      expect(WbiSign.unavailableSignCount, 0);
      expect(keys.calls, 1, reason: '同一把新鲜 key 复用，不重取');
    });
  });
}
