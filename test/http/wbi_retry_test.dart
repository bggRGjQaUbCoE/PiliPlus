import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/error_msg.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'scripted_adapter.dart';

class _MemoryStore implements WbiKeyStore {
  @override
  int? timestamp;
  @override
  String? mixinKey;
  int clears = 0;

  @override
  Future<void> write(String mixinKey, int timestamp) async {
    this.mixinKey = mixinKey;
    this.timestamp = timestamp;
  }

  @override
  Future<void> clear() async {
    mixinKey = null;
    timestamp = null;
    clears++;
  }
}

/// 逐次返回脚本化 key 的 fetchKeys，并计数。
class _Keys {
  _Keys(this.script);
  final List<String> script;
  int calls = 0;

  Future<String> call() async {
    final i = calls++;
    return i < script.length ? script[i] : script.last;
  }
}

const _riskBody = {'code': -352, 'message': '风控校验失败，请检查登录状态'};

void main() {
  late Directory tempDir;
  late Box<dynamic> setting;
  late _MemoryStore store;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-lane-w-wbi-');
    Hive.init(tempDir.path);
    setting = await Hive.openBox<dynamic>('setting');
    // `Pref` 的静态箱只读 GStorage 的字段，注入后 `Request()` 才能在纯 Dart 里构造。
    GStorage.setting = setting;
    // 关掉 dio 层重试：本文件要数的是出口自己那一次重放。
    await setting.put(SettingBoxKey.retryCount, 0);
    await setting.put(SettingBoxKey.enableHttp2, false);
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() {
    store = _MemoryStore();
    WbiSign.store = store;
    WbiSign.resetBackoffForTest();
  });

  /// 把脚本化 adapter 挂到生产 dio 上：`Request()` 的拦截器链保持不变。
  ScriptedAdapter install(
    FutureOr<ResponseBody> Function(RequestOptions options, int call) script,
  ) {
    Request(); // 触发 dio 单例构造（否则 `Request.dio` 还是 `late` 未初始化）
    final adapter = ScriptedAdapter(script);
    Request.dio.httpClientAdapter = adapter;
    return adapter;
  }

  group('Request 出口：wbi 请求命中 -352', () {
    test('invalidate() 后重放恰好一次，且重放带新 key 的签名', () async {
      final keys = _Keys(['KEY_OLD', 'KEY_NEW']);
      WbiSign.fetchKeys = keys.call;
      final adapter = install(
        (_, call) => jsonBody(
          call == 1 ? _riskBody : {'code': 0, 'data': 'ok'},
          200,
        ),
      );

      final params = await WbiSign.makSign({'a': 1});
      expect(params['w_rid'], isNotNull);
      final firstRid = params['w_rid'];

      final res = await Request().get('/x/test', queryParameters: params);

      expect(res.data['code'], 0);
      expect(adapter.calls, 2, reason: '首发 + 重放，恰好两次');
      expect(store.clears, 1, reason: '命中 -352 必须作废旧 key');
      expect(store.mixinKey, 'KEY_NEW', reason: '重放前重新取到 key');
      expect(keys.calls, 2);
      expect(firstRid, isNot(params['w_rid']), reason: '重放必须带新签名');
    });

    test('持续 -352 只重放一次，不死循环', () async {
      WbiSign.fetchKeys = _Keys(['KEY_OLD', 'KEY_NEW']).call;
      final adapter = install((_, _) => jsonBody(_riskBody, 200));

      final res = await Request().get(
        '/x/test',
        queryParameters: await WbiSign.makSign({'a': 1}),
      );

      expect(adapter.calls, 2, reason: '第二次仍是 -352 也原样返回，不再重放');
      expect(res.data['code'], -352);
      expect(store.clears, 1);
    });

    test('非 wbi 请求即使 -352 也不重放、不作废 key', () async {
      WbiSign.fetchKeys = _Keys(['KEY_OLD', 'KEY_NEW']).call;
      final adapter = install((_, _) => jsonBody(_riskBody, 200));

      final res = await Request().get('/x/plain', queryParameters: {'a': 1});

      expect(adapter.calls, 1);
      expect(store.clears, 0);
      expect(res.data['code'], -352);
    });

    test('body 里的 wbi 签名同样自愈（msg / live 走 data:）', () async {
      WbiSign.fetchKeys = _Keys(['KEY_OLD', 'KEY_NEW']).call;
      final adapter = install(
        (_, call) => jsonBody(
          call == 1 ? _riskBody : {'code': 0, 'data': 'ok'},
          200,
        ),
      );

      final data = await WbiSign.makSign({'a': 1});
      final res = await Request().post('/x/body', data: data);

      expect(res.data['code'], 0);
      expect(adapter.calls, 2);
      expect(store.clears, 1);
    });

    test('重放阶段取不到 key ⇒ 折成既有 Error 语义，不抛异常', () async {
      // 首发拿到 KEY_OLD；invalidate 之后的重取失败。
      WbiSign.fetchKeys = _Keys(['KEY_OLD', '']).call;
      // 用非 error_msg 文案的 body：能区分「折叠」与「原样返回首发响应」。
      final adapter = install(
        (_, _) => jsonBody({'code': -352, 'message': '服务端原始文案'}, 200),
      );

      final params = await WbiSign.makSign({'a': 1});
      // 抛异常则本测试直接变红：`WbiKeyUnavailable` 不许冒到调用方。
      final res = await Request().get('/x/test', queryParameters: params);

      expect(adapter.calls, 1, reason: '没有第二次请求可发');
      expect(res.data['code'], -352);
      expect(res.data['message'], errorMsg[-352]);
      expect(res.data['message'], isNot('服务端原始文案'), reason: '确实折叠成了 error_msg 口径');
      expect(store.clears, 1);
    });
  });
}
