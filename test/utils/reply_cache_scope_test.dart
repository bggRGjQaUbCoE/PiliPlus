import 'dart:typed_data';

import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 本地「我的评论」缓存（`GStorage.reply`）的**账号隔离与 LRU 记账**
/// （B3-02，Batch4 lane A）。箱由测试注入，驱动的是生产代码 [ReplyCache]；
/// 纯 Dart + fake 箱，不读写真实 Hive 文件。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `adoptLegacyKeys` 不加「箱里已有 scoped 数据就不收编」的判断：第一组
///   「箱内已有 scoped 数据时不收编旧键」红（旧实现把 A 的旧数据归给 B）；
/// - `adoptLegacyKeys` 不写 `legacyOwnerCacheKey`：第二组「后来出现的旧键」
///   红（换账号后又收编一次）；
/// - `adoptLegacyKeys` 不补 recency：第三组 `recency` 断言红（迁移来的条目
///   不在顺序表里）；
/// - `_evict` 把未记账的键插到队首（当最旧）：第三组「未记账的键不被优先
///   淘汰」红；
/// - `_evict` 按全箱而不是按账号淘汰：第四组「B 写入不淘汰 A 的条目」红。
void main() {
  late FakeBox<Uint8List> box;
  late FakeBox<dynamic> meta;

  Uint8List bytes(int id) => Uint8List.fromList([id]);
  List<int> ids(Iterable<Uint8List> values) =>
      values.map((e) => e.first).toList()..sort();

  ReplyCache cacheFor(int mid, {int? capacity}) =>
      ReplyCache(box: box, meta: meta, mid: mid, capacity: capacity);

  setUp(() {
    box = FakeBox<Uint8List>();
    meta = FakeBox<dynamic>();
  });

  group('旧键归属（B3-02）', () {
    test('箱内已有 scoped 数据时不收编旧键', () async {
      // 账号 A 升级后已经写过 scoped 数据；旧键来自旧版本/旧归档，身份不明。
      await box.put('111_1', bytes(1));
      await box.put('777', bytes(7));

      expect(
        cacheFor(222).values(),
        isEmpty,
        reason: '身份不明的旧键不能归给现在打开页面的账号',
      );
      expect(box.containsKey('777'), isTrue, reason: '旧键原样留着，匿名态还能读');
      expect(box.containsKey('222_777'), isFalse);
    });

    test('首次升级（箱内没有 scoped 数据）收编一次并记下归属', () async {
      await box.put('117', bytes(117));

      expect(ids(cacheFor(111).values()), [117]);
      expect(box.containsKey('111_117'), isTrue);
      expect(box.containsKey('117'), isFalse);
      expect(meta.get(ReplyCache.legacyOwnerCacheKey), 111, reason: '归属要留痕');
      expect(cacheFor(333).values(), isEmpty, reason: '归属后不会串到别的账号');
    });

    test('归属记录之后，后来出现的旧键只能由归属账号收编', () async {
      await box.put('117', bytes(117));
      expect(ids(cacheFor(111).values()), [117]);
      // 之后又从一个旧客户端/旧归档写进来一个裸键
      await box.put('118', bytes(118));

      expect(cacheFor(333).values(), isEmpty, reason: '别的账号不该接手');
      expect(box.containsKey('118'), isTrue);
      expect(box.containsKey('333_118'), isFalse);
      expect(ids(cacheFor(111).values()), [117, 118], reason: '归属账号仍可收编');
    });
  });

  group('LRU 记账', () {
    test('adopt 的条目进 recency，不被当成最旧优先淘汰', () async {
      await box.put('5', bytes(5));
      final cache = cacheFor(111, capacity: 2);
      expect(cache.values(), hasLength(1));

      expect(
        meta.get(ReplyCache.recencyCacheKey),
        contains('111_5'),
        reason: '迁移来的条目必须进顺序表',
      );

      await cache.put('6', bytes(6));
      expect(ids(cache.values()), [5, 6], reason: '容量刚好装满，谁都不淘汰');
      await cache.put('7', bytes(7));
      expect(ids(cache.values()), [6, 7], reason: '淘汰顺序按 recency 走');
    });

    test('未记账的键不插队首当最旧', () async {
      final cache = cacheFor(111, capacity: 3);
      await cache.put('1', bytes(1));
      await cache.put('2', bytes(2));
      // 绕过 ReplyCache 的写入（旧版导入路径），不在顺序表里
      await box.put('111_3', bytes(3));

      await cache.put('4', bytes(4));

      expect(
        box.containsKey('111_3'),
        isTrue,
        reason: '没有记账的键不该优先被淘汰',
      );
      expect(box.containsKey('111_1'), isFalse, reason: '淘汰的是最旧的已记账条目');
    });
  });

  group('同箱两账号', () {
    test('B 写入不淘汰 A 的条目', () async {
      final a = cacheFor(111, capacity: 2);
      final b = cacheFor(222, capacity: 2);
      await a.put('1', bytes(1));
      await a.put('2', bytes(2));
      await b.put('3', bytes(3));
      await b.put('4', bytes(4));
      // 超过 B 自己的上限：只能淘汰 B 的最旧条目
      await b.put('5', bytes(5));

      expect(ids(a.values()), [1, 2], reason: 'A 的条目一条都不许少');
      expect(ids(b.values()), [4, 5]);
      expect(box.containsKey('111_1'), isTrue);
      expect(box.containsKey('222_3'), isFalse);
    });

    test('同一个 rpid 各存各的，互不可见', () async {
      await cacheFor(111).put('42', bytes(1));
      await cacheFor(222).put('42', bytes(2));

      expect(ids(cacheFor(111).values()), [1]);
      expect(ids(cacheFor(222).values()), [2]);
      expect(box.containsKey('111_42'), isTrue);
      expect(box.containsKey('222_42'), isTrue);
    });
  });
}

/// SCOPE-A 只允许改两个测试文件，所以 fake 箱各自内联一份（不新增共享 helper）。
/// 只实现 [ReplyCache]/[ConfigArchive] 用到的那部分 `Box` API，其余成员走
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
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    for (final key in keys) {
      _data.remove(key);
    }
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
