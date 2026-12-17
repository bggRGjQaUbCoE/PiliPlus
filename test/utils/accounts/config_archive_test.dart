import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/utils/config_archive.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 构造一个只含 [entries]（名字 -> 内容）的 zip
Uint8List _buildZip(
  Map<String, String> entries, {
  CompressionType compression = CompressionType.deflate,
}) {
  final archive = Archive();
  entries.forEach((name, content) {
    archive.add(
      ArchiveFile.string(name, content)..compression = compression,
    );
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// 把 zip 里第一个条目的数据改一个字节：stored（无压缩）条目改完仍能正常解出，
/// 只是内容与头部记录的 CRC32 不再匹配。
Uint8List _corruptFirstEntryPayload(Uint8List zip) {
  final data = Uint8List.fromList(zip);
  expect(data[0], 0x50); // 'P'
  expect(data[1], 0x4b); // 'K'
  final nameLength = data[26] | (data[27] << 8);
  final extraLength = data[28] | (data[29] << 8);
  final payloadStart = 30 + nameLength + extraLength;
  expect(payloadStart, lessThan(data.length));
  data[payloadStart] ^= 0xff;
  return data;
}

void main() {
  group('decodeVerified', () {
    test('正常归档可以通过校验并读出内容', () {
      final archive = ConfigArchive.decodeVerified(
        _buildZip({'setting.json': '{"a":1}'}),
      );

      expect(utf8.decode(archive.find('setting.json')!.content), '{"a":1}');
    });

    test('内容被篡改（CRC32 不匹配）的归档必须被拒绝', () {
      final broken = _corruptFirstEntryPayload(
        _buildZip({'setting.json': 'x' * 256}, compression: CompressionType.none),
      );

      // 数据仍可解出（stored），只有 CRC32 能发现被改过
      expect(
        () => ConfigArchive.decodeVerified(broken),
        throwsA(isA<ArchiveChecksumException>()),
      );
    });

    test('空字节不是合法归档，必须抛异常', () {
      expect(() => ConfigArchive.decodeVerified(Uint8List(0)), throwsA(anything));
    });
  });

  group('containsCredentials', () {
    test('导出数据含 accessKey 时判定为含凭据', () {
      expect(
        ConfigArchive.containsCredentials({
          '123': {
            'cookies': {'DedeUserID': '123', 'buvid3': 'b'},
            'accessKey': 'token',
            'refresh': null,
          },
        }),
        isTrue,
      );
    });

    test('导出数据含 SESSDATA / bili_jct 时判定为含凭据', () {
      expect(
        ConfigArchive.containsCredentials({
          '123': {
            'cookies': {'DedeUserID': '123', 'SESSDATA': 'sess'},
          },
        }),
        isTrue,
      );
      expect(
        ConfigArchive.containsCredentials({
          '123': {
            'cookies': {'bili_jct': 'jct'},
          },
        }),
        isTrue,
      );
    });

    test('只有匿名标识时判定为不含凭据', () {
      expect(
        ConfigArchive.containsCredentials({
          '123': {
            'cookies': {'DedeUserID': '123', 'buvid3': 'b'},
            'accessKey': null,
            'refresh': '',
          },
        }),
        isFalse,
      );
      expect(ConfigArchive.containsCredentials(<String, dynamic>{}), isFalse);
      expect(ConfigArchive.containsCredentials(null), isFalse);
      expect(ConfigArchive.containsCredentials('not a map'), isFalse);
    });
  });

  /// B3-02：`reply.json` 必须带账号归属，导入只写归档账号的 scoped 键。
  ///
  /// 阴性对照（改回旧实现 → 本组变红）：
  /// - 导出用 `box.values`（不按 mid 过滤，不写 `mid` 字段）：第一/二组红；
  /// - 导入用 `box.putAll(json2ReplyProto(...))`（裸 rpid 键）：第三组
  ///   `box.keys` 与 `meta[recency]` 红；
  /// - 导入不校验 `mid`（`mid = 0` / 裸数组照写）：第四/五组红，且之后第一个
  ///   登录的账号会通过 `adoptLegacyKeys` 认领这批数据。
  group('reply.json 的账号归属（B3-02）', () {
    late FakeBox<Uint8List> box;
    late FakeBox<dynamic> meta;

    Map<String, dynamic> itemJson(int rpid) => {'id': rpid, 'oid': rpid * 10};
    Uint8List valueOf(int rpid) => (ReplyInfo.create()
          ..mergeFromProto3Json(itemJson(rpid)))
        .writeToBuffer();
    int idOf(Object? item) => int.parse((item as Map)['id'].toString());
    ReplyCache cacheFor(int mid) =>
        ReplyCache(box: box, meta: meta, mid: mid);

    setUp(() {
      box = FakeBox<Uint8List>();
      meta = FakeBox<dynamic>();
    });

    test('导出只含当前账号的评论，并带上归属 mid', () async {
      await box.put('111_1', valueOf(1));
      await box.put('222_2', valueOf(2));
      await box.put('3', valueOf(3)); // 身份不明的旧键

      final json =
          jsonDecode(
                ConfigArchive.exportReplyJson(box: box, meta: meta, mid: 111)!,
              )
              as Map;

      expect(json['mid'], 111);
      expect(
        [for (final item in json['items'] as List) idOf(item)],
        [1],
        reason: '别的账号的评论、身份不明的旧键都不能进归档',
      );
    });

    test('导出不带账号归属时导入拒收：不写进之后第一个登录的账号', () async {
      await box.put('9', valueOf(9)); // 匿名态数据

      final json =
          jsonDecode(
                ConfigArchive.exportReplyJson(box: box, meta: meta, mid: 0)!,
              )
              as Map;
      expect(json['mid'], 0);
      expect([for (final item in json['items'] as List) idOf(item)], [9]);

      final target = FakeBox<Uint8List>();
      final targetMeta = FakeBox<dynamic>();
      final warning = await ConfigArchive.importReplyJson(
        json,
        box: target,
        meta: targetMeta,
      );

      expect(warning, isNotNull, reason: '要给用户一个提示');
      expect(target.length, 0, reason: '没有归属就不写');
      expect(
        ReplyCache(box: target, meta: targetMeta, mid: 222).values(),
        isEmpty,
        reason: '之后第一个登录的账号也不该从这里读到什么',
      );
    });

    test('导入写到归档所属账号的 scoped 键，不产生裸 rpid 键', () async {
      final warning = await ConfigArchive.importReplyJson({
        'mid': 111,
        'items': [itemJson(1), itemJson(2)],
      }, box: box, meta: meta);

      expect(warning, isNull);
      expect(box.keys, ['111_1', '111_2']);
      expect(
        box.keys.where((key) => !(key as String).contains('_')),
        isEmpty,
        reason: '不得落裸 rpid 键',
      );
      expect(
        meta.get(ReplyCache.recencyCacheKey),
        ['111_1', '111_2'],
        reason: '导入也走 LRU 记账',
      );
    });

    test('归档账号不是当前账号时，别的账号看不到这批评论', () async {
      await ConfigArchive.importReplyJson({
        'mid': 111,
        'items': [itemJson(1)],
      }, box: box, meta: meta);

      expect(cacheFor(222).values(), isEmpty);
      expect(cacheFor(111).values(), hasLength(1));
    });

    test('升级前的裸数组没有归属：整包跳过且不落裸键', () async {
      final warning = await ConfigArchive.importReplyJson(
        [itemJson(1)],
        box: box,
        meta: meta,
      );

      expect(warning, isNotNull);
      expect(box.length, 0);
      expect(cacheFor(222).values(), isEmpty);
    });
  });
}

/// SCOPE-A 只允许改两个测试文件，所以 fake 箱各自内联一份（不新增共享 helper）。
/// 只实现 [ConfigArchive]/[ReplyCache] 用到的 `Box` API，其余成员走
/// [noSuchMethod] 直接炸，避免测试悄悄依赖未实现的语义。
class FakeBox<T> implements Box<T> {
  final Map<dynamic, T> _data = {};

  @override
  String get name => 'fake';

  @override
  bool get isOpen => true;

  @override
  bool get lazy => false;

  @override
  String? get path => null;

  @override
  Iterable<dynamic> get keys => _data.keys;

  @override
  Iterable<T> get values => _data.values;

  @override
  int get length => _data.length;

  @override
  bool get isEmpty => _data.isEmpty;

  @override
  bool get isNotEmpty => _data.isNotEmpty;

  @override
  bool containsKey(dynamic key) => _data.containsKey(key);

  @override
  T? get(dynamic key, {T? defaultValue}) =>
      _data.containsKey(key) ? _data[key] : defaultValue;

  @override
  Future<void> put(dynamic key, T value) async {
    _data[key] = value;
  }

  @override
  Future<void> putAll(Map<dynamic, T> entries) async {
    _data.addAll(entries);
  }

  @override
  Future<void> delete(dynamic key) async {
    _data.remove(key);
  }

  @override
  Future<int> clear() async {
    final count = _data.length;
    _data.clear();
    return count;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FakeBox.${invocation.memberName} 未实现');
}
