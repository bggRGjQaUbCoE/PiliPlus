import 'dart:io';

import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/models_new/live/live_trace/data.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart' show Transformer;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// dio 真正写进 URL 的键：`Transformer.urlEncodeQueryMap` 就是请求实际走的那条路。
/// 按出现次数展开，所以「List 被逐元素展开」也算不一致。
List<String> _sentKeys(Map<String, Object> params) =>
    Transformer.urlEncodeQueryMap(params)
        .split('&')
        .where((pair) => pair.isNotEmpty)
        .map((pair) => Uri.decodeQueryComponent(pair.split('=').first))
        .toList()
      ..sort();

/// 交叉断言的比较口径：签名体涵盖的键 vs 真正发出去的键。
/// 两边都不含 `w_rid` —— 它是签名的产物本身，签名体里没有它、但它确实会发出去，
/// 否则服务端没法校验。
({List<String> signed, List<String> sent}) _keySets(
  Map<String, Object> signed,
) {
  final sent = _sentKeys(signed)..remove('w_rid');
  final signedKeys = signed.keys.where((key) => key != 'w_rid').toList()
    ..sort();
  return (signed: signedKeys, sent: sent);
}

LiveTraceReq _traceReq() => LiveTraceReq(
  parentAreaId: 1,
  areaId: 2,
  roomId: 3,
  liveBuvid: 'buvid',
  ruid: 4,
);

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-trace-sign-');
    Hive.init(tempDir.path);
    GStorage.localCache = await Hive.openBox('localCache');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  // 缓存里放一份当天的新鲜 mixinKey：wbi 取 key 不触网。
  setUp(() async {
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: 'MIXIN_KEY',
    });
  });

  test('liveTraceE 的签名键集合 == dio 实际发送的键集合（B4-01）', () async {
    final params = LiveHttp.liveTraceEParams(
      traceReq: _traceReq(),
      csrf: 'csrf',
      ts: 1700000000000,
    );
    final signed = await WbiSign.makSign(params);

    expect(signed.containsKey('w_rid'), isTrue);
    expect(_sentKeys(signed), contains('w_rid'), reason: 'w_rid 必须发出去');

    final sets = _keySets(signed);
    expect(sets.sent, sets.signed);
  });

  test('liveTraceE 的参数里不含空 List（空 List 签名有、请求里没有）', () {
    final params = LiveHttp.liveTraceEParams(
      traceReq: _traceReq(),
      csrf: 'csrf',
      ts: 1700000000000,
    );

    expect(params.values.whereType<List<Object?>>(), isEmpty);
    expect(params.containsKey('heart_beat'), isFalse);
    // 标量参数照样齐全（不是靠删键删过头）
    expect(
      params.keys,
      containsAll(['id', 'device', 'ruid', 'ts', 'is_patch']),
    );
  });

  test('交叉断言对空 List / 非空 List 都会报红（阴性对照）', () async {
    final empty = {
      ...LiveHttp.liveTraceEParams(
        traceReq: _traceReq(),
        csrf: 'csrf',
        ts: 1700000000000,
      ),
      'heart_beat': const <int>[],
    };
    final emptySets = _keySets(await WbiSign.makSign(empty));
    expect(emptySets.sent, isNot(emptySets.signed));

    final filled = {
      ...LiveHttp.liveTraceEParams(
        traceReq: _traceReq(),
        csrf: 'csrf',
        ts: 1700000000000,
      ),
      'heart_beat': const <int>[1, 2],
    };
    final filledSets = _keySets(await WbiSign.makSign(filled));
    expect(filledSets.sent, isNot(filledSets.signed));
  });
}
