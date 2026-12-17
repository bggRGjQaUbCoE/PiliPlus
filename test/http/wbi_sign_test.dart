import 'dart:convert';

import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// 独立重算 `w_rid`：签名体 = 除 `w_rid` 外的全部键按字典序拼成的 query。
/// 用它断言「真的用了哪把 key」，而不是只看「有个 w_rid」。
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

class _MemoryStore implements WbiKeyStore {
  int? timestamp;
  String? mixinKey;
  int writes = 0;
  int clears = 0;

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
    clears++;
  }
}

void main() {
  late _MemoryStore store;

  setUp(() async {
    store = _MemoryStore();
    WbiSign.store = store;
    WbiSign.fetchKeys = () async => 'DEFAULT_KEY';
    WbiSign.unavailableSignCount = 0;
    WbiSign.resetBackoffForTest();
    await WbiSign.invalidate();
    store.clears = 0; // `invalidate()` 自己会清一次，本文件的 clears 只数被测路径
  });

  group('isFresh', () {
    final now = DateTime(2026, 1, 5, 10);

    test('same calendar day is fresh', () {
      expect(WbiSign.isFresh(DateTime(2026, 1, 5, 0, 1).millisecondsSinceEpoch, now),
          isTrue);
      expect(WbiSign.isFresh(DateTime(2026, 1, 5, 23, 59).millisecondsSinceEpoch, now),
          isTrue);
    });

    test('same day-of-month in another month is stale', () {
      expect(
        WbiSign.isFresh(
          DateTime(2026, 2, 5, 10).millisecondsSinceEpoch,
          now,
        ),
        isFalse,
      );
      expect(
        WbiSign.isFresh(
          DateTime(2025, 1, 5, 10).millisecondsSinceEpoch,
          now,
        ),
        isFalse,
      );
    });
  });

  group('getWbiKeys', () {
    test('fresh cached key is reused without fetching', () async {
      store
        ..mixinKey = 'CACHED'
        ..timestamp = DateTime.now().millisecondsSinceEpoch;
      var calls = 0;
      WbiSign.fetchKeys = () async {
        calls++;
        return 'FRESH';
      };

      expect(await WbiSign.getWbiKeys(), 'CACHED');
      expect(calls, 0);
    });

    test('stale cache fetches and persists key with timestamp', () async {
      store
        ..mixinKey = 'OLD'
        ..timestamp = DateTime(2000).millisecondsSinceEpoch;
      WbiSign.fetchKeys = () async => 'NEW';

      expect(await WbiSign.getWbiKeys(), 'NEW');
      expect(store.mixinKey, 'NEW');
      expect(store.timestamp, isNotNull);
    });

    test('failure is not cached and a later call retries', () async {
      var calls = 0;
      WbiSign.fetchKeys = () async {
        calls++;
        if (calls == 1) {
          throw Exception('network down');
        }
        return 'RECOVERED';
      };

      expect(await WbiSign.getWbiKeys(), '');
      expect(calls, 1);
      expect(store.mixinKey, isNull);
      expect(store.timestamp, isNull);
      expect(store.writes, 0);

      expect(await WbiSign.getWbiKeys(), 'RECOVERED');
      expect(calls, 2);
      expect(store.mixinKey, 'RECOVERED');
      expect(store.timestamp, isNotNull);
    });

    test('empty key is not cached and a later call retries', () async {
      var calls = 0;
      WbiSign.fetchKeys = () async {
        calls++;
        return calls == 1 ? '' : 'KEY';
      };

      expect(await WbiSign.getWbiKeys(), '');
      expect(store.mixinKey, isNull);
      expect(store.writes, 0);

      expect(await WbiSign.getWbiKeys(), 'KEY');
      expect(calls, 2);
      expect(store.mixinKey, 'KEY');
    });

    test('invalidate clears cache and forces a refetch', () async {
      store
        ..mixinKey = 'CACHED'
        ..timestamp = DateTime.now().millisecondsSinceEpoch;
      var calls = 0;
      WbiSign.fetchKeys = () async {
        calls++;
        return 'REFETCHED';
      };

      expect(await WbiSign.getWbiKeys(), 'CACHED');
      await WbiSign.invalidate();
      expect(store.mixinKey, isNull);
      expect(await WbiSign.getWbiKeys(), 'REFETCHED');
      expect(calls, 1);
    });
  });

  group('makSign 空 key 自愈', () {
    test('空 key 先 invalidate 重取，恰好重取一次', () async {
      var calls = 0;
      WbiSign.fetchKeys = () async {
        calls++;
        return calls == 1 ? '' : 'KEY_NEW';
      };

      final params = await WbiSign.makSign({'a': 1});

      expect(calls, 2, reason: '首发空 → 作废重取一次，不再多取');
      expect(store.mixinKey, 'KEY_NEW');
      expect(store.clears, 1, reason: '重取前必须作废旧 key');
      expect(WbiSign.unavailableSignCount, 0, reason: '自愈成功不计失败');
      expect(params['w_rid'], _rid(params, 'KEY_NEW'));
      expect(params['w_rid'], isNot(_rid(params, 'KEY_OLD')));
    });

    test('重取后仍空 ⇒ 保持 fail-soft（不抛、照签）并计数', () async {
      var calls = 0;
      WbiSign.fetchKeys = () async {
        calls++;
        return '';
      };

      final params = await WbiSign.makSign({'a': 1});

      expect(calls, 2, reason: '重取只做一次');
      expect(WbiSign.unavailableSignCount, 1);
      expect(params['wts'], isNotNull);
      expect(params['w_rid'], _rid(params, ''), reason: '空 key 历史语义不变');
    });

    test('key 可用时不额外作废、不重取', () async {
      var calls = 0;
      WbiSign.fetchKeys = () async {
        calls++;
        return 'KEY_OK';
      };

      final params = await WbiSign.makSign({'a': 1});

      expect(calls, 1);
      expect(store.clears, 0);
      expect(WbiSign.unavailableSignCount, 0);
      expect(params['w_rid'], _rid(params, 'KEY_OK'));
    });

    test('WbiKeyUnavailable 是 Exception 子类型（可被 on Exception 捕获）', () {
      expect(const WbiKeyUnavailable(), isA<Exception>());
    });
  });
}
