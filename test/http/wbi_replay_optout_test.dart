import 'dart:async';
import 'dart:io';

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

/// 逐次返回脚本化 key 的 fetchKeys（末项重复）。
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

/// 写调用点的 shape：`Options(extra: {'wbiNoReplay': true})`。
Options _noReplay() => Options(
  contentType: Headers.formUrlEncodedContentType,
  extra: {Request.wbiNoReplayExtra: true},
);

void main() {
  late Directory tempDir;
  late Box<dynamic> setting;
  late _MemoryStore store;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-b6-w-optout-');
    Hive.init(tempDir.path);
    setting = await Hive.openBox<dynamic>('setting');
    GStorage.setting = setting;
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

  ScriptedAdapter install(
    FutureOr<ResponseBody> Function(RequestOptions options, int call) script,
  ) {
    Request(); // 触发 dio 单例构造
    final adapter = ScriptedAdapter(script);
    Request.dio.httpClientAdapter = adapter;
    return adapter;
  }

  group('写接口重放开关 options.extra[wbiNoReplay]', () {
    test('带开关的请求命中 -352 ⇒ 只发 1 次，但仍作废旧 key', () async {
      final keys = _Keys(['KEY_OLD', 'KEY_NEW']);
      WbiSign.fetchKeys = keys.call;
      final adapter = install(
        (_, call) => jsonBody(
          call == 1 ? _riskBody : {'code': 0, 'data': 'ok'},
          200,
        ),
      );

      final data = await WbiSign.makSign({'a': 1});
      final firstRid = data['w_rid'];
      final res = await Request().post(
        '/x/dyn/create',
        data: data,
        options: _noReplay(),
      );

      expect(adapter.calls, 1, reason: '不可重放的写接口不得二次提交');
      expect(res.data['code'], -352);
      expect(res.data['message'], _riskBody['message'], reason: '首发响应原样返回');
      expect(store.clears, 1, reason: 'key 仍要作废，交给下一次请求');
      expect(keys.calls, 1, reason: '不重放 ⇒ 不重新取 key');
      expect(data['w_rid'], firstRid, reason: '参数未被就地重签');
    });

    test('不带开关的同一请求仍重放 1 次（阳性对照）', () async {
      WbiSign.fetchKeys = _Keys(['KEY_OLD', 'KEY_NEW']).call;
      final adapter = install(
        (_, call) => jsonBody(
          call == 1 ? _riskBody : {'code': 0, 'data': 'ok'},
          200,
        ),
      );

      final res = await Request().post(
        '/x/dyn/create',
        data: await WbiSign.makSign({'a': 1}),
      );

      expect(adapter.calls, 2, reason: '默认行为不变：首发 + 重放');
      expect(res.data['code'], 0);
      expect(store.clears, 1);
    });

    test('带开关但响应非 -352 ⇒ 行为完全不变（不白丢请求）', () async {
      final keys = _Keys(['KEY_OLD']);
      WbiSign.fetchKeys = keys.call;
      final adapter = install(
        (_, _) => jsonBody({'code': -101, 'message': '账号未登录'}, 200),
      );

      final params = await WbiSign.makSign({'a': 1});
      final res = await Request().post(
        '/x/dyn/create',
        data: params,
        options: _noReplay(),
      );

      expect(adapter.calls, 1);
      expect(res.data['code'], -101, reason: '非风控失败码原样返回');
      expect(store.clears, 0, reason: '没命中 -352 就不作废 key');
      expect(keys.calls, 1);
    });

    test('带开关的请求重放阶段的取 key 失败不会发生（无重放就无 WbiKeyUnavailable）', () async {
      // 首发拿到 KEY_OLD；退避/失败场景下重放阶段本会抛 WbiKeyUnavailable。
      WbiSign.fetchKeys = _Keys(['KEY_OLD', '']).call;
      final adapter = install((_, _) => jsonBody(_riskBody, 200));

      final res = await Request().post(
        '/x/dyn/create',
        data: await WbiSign.makSign({'a': 1}),
        options: _noReplay(),
      );

      expect(adapter.calls, 1);
      expect(res.data['code'], -352);
      expect(store.clears, 1);
    });
  });

  group('query 里的 wbi 签名同样尊重开关', () {
    test('editDyn 形状（POST + queryParameters）带开关 ⇒ 只发 1 次', () async {
      WbiSign.fetchKeys = _Keys(['KEY_OLD', 'KEY_NEW']).call;
      final adapter = install(
        (_, call) => jsonBody(
          call == 1 ? _riskBody : {'code': 0, 'data': 'ok'},
          200,
        ),
      );

      final params = await WbiSign.makSign({'platform': 'web'});
      final res = await Request().post(
        '/x/dyn/edit',
        queryParameters: params,
        data: {'dyn_req': 'x'},
        options: Options(
          contentType: Headers.jsonContentType,
          extra: {Request.wbiNoReplayExtra: true},
        ),
      );

      expect(adapter.calls, 1);
      expect(res.data['code'], -352);
      expect(store.clears, 1);
    });
  });
}
