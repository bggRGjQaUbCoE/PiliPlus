import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliPlus/grpc/bilibili/pagination.pb.dart'
    show FeedPaginationReply;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/main.dart' show MyApp;
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 读出口加固回归：
/// - 整页被关键词过滤时是迭代拉页 + 页数封顶，不是无上限递归；
/// - 推荐项 `owner`/`stat`/`title`/`duration`/`rcmd_reason` 坏样本不抛 `TypeError`；
/// - `Pref.defaultTextScale` 越界值读出口 clamp 到 `[0.8, 2.0]`，非法值回落 1.0。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `loadMainListFilteredPages` 去掉 `pages < maxFilteredMainListPages`：
///   「每页都被过滤 ⇒ 拉到第 5 页就停」变红（假 fetch 会一直有下一页）；
/// - `RcmdVideoItemModel.fromJson` 恢复裸 `Owner.fromJson(json["owner"])`：
///   owner/stat 缺失与类型错两组变红；
/// - `_builder` 恢复 `TextScaler.linear(Pref.defaultTextScale)`（即去掉 `clampTextScale`）：
///   超上限/负数/NaN 两组变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;
  late FakeBox<dynamic> localCache;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    localCache = FakeBox<dynamic>('localCache');
    GStorage.setting = setting;
    GStorage.localCache = localCache;
  });

  setUp(() {
    setting.data.clear();
    localCache.data.clear();
    // `ReplyGrpc` 的静态开关是 `Pref` 的进程级快照，用例之间必须复位。
    ReplyGrpc.enableFilter = false;
    ReplyGrpc.replyRegExp = RegExp('');
  });

  group('整页被过滤时迭代拉页并封顶（不再无限递归）', () {
    MainListReply page({
      String nextOffset = '',
      bool isEnd = false,
      List<ReplyInfo> replies = const [],
      ReplyInfo? upTop,
    }) {
      return MainListReply(
        paginationReply: FeedPaginationReply(nextOffset: nextOffset),
        cursor: CursorReply(isEnd: isEnd),
        replies: replies,
        upTop: upTop,
      );
    }

    test('每页都被过滤 ⇒ 拉满页数上限就返回当前页，offset 保留可续', () async {
      final requested = <String?>[];
      var seq = 0;

      final result = await ReplyGrpc.loadMainListFilteredPages(
        offset: null,
        fetchPage: (offset) async {
          requested.add(offset);
          seq++;
          // 每页都「空」，但服务端一直给下一页 ⇒ 旧递归会一直往下走。
          return Success(page(nextOffset: 'offset-$seq'));
        },
      );

      expect(ReplyGrpc.maxFilteredMainListPages, 5);
      expect(requested.length, ReplyGrpc.maxFilteredMainListPages);
      expect(requested, <String?>[
        null,
        'offset-1',
        'offset-2',
        'offset-3',
        'offset-4',
      ]);
      expect(
        result.data.paginationReply.nextOffset,
        'offset-5',
        reason: '返回当前页，nextOffset 仍在 ⇒ 加载更多可以续上',
      );
    });

    test('第一页整页被过滤、第二页有可见回复 ⇒ 停在第 2 页', () async {
      ReplyGrpc.replyRegExp = RegExp('广告位');
      ReplyGrpc.enableFilter = true;

      final requested = <String?>[];
      final result = await ReplyGrpc.loadMainListFilteredPages(
        offset: null,
        fetchPage: (offset) async {
          requested.add(offset);
          if (offset == null) {
            return Success(
              page(
                nextOffset: 'page-2',
                replies: [ReplyInfo(content: Content(message: '广告位招租'))],
              ),
            );
          }
          return Success(
            page(
              nextOffset: 'page-3',
              replies: [ReplyInfo(content: Content(message: '正常评论'))],
            ),
          );
        },
      );

      expect(requested, <String?>[null, 'page-2']);
      expect(result.data.replies, hasLength(1));
      expect(
        result.data.replies.single.content.message,
        '正常评论',
        reason: '过滤只丢命中项，可见回复原样返回',
      );
    });

    test('第一页有可见回复 ⇒ 只拉一页', () async {
      var calls = 0;
      final result = await ReplyGrpc.loadMainListFilteredPages(
        offset: 'first',
        fetchPage: (offset) async {
          calls++;
          expect(offset, 'first');
          return Success(
            page(
              nextOffset: 'next',
              replies: [ReplyInfo(content: Content(message: '评论'))],
            ),
          );
        },
      );

      expect(calls, 1);
      expect(result.data.replies, hasLength(1));
    });

    test('页内无回复但有 UP 置顶 ⇒ 只拉一页（置顶即内容）', () async {
      var calls = 0;
      final result = await ReplyGrpc.loadMainListFilteredPages(
        offset: null,
        fetchPage: (offset) async {
          calls++;
          return Success(
            page(
              nextOffset: 'next',
              upTop: ReplyInfo(content: Content(message: 'UP 置顶')),
            ),
          );
        },
      );

      expect(calls, 1);
      expect(result.data.hasUpTop(), isTrue);
    });

    test('isEnd 或 nextOffset 为空 ⇒ 不再续拉', () async {
      var calls = 0;
      Future<LoadingState<MainListReply>> fetch(String? offset) async {
        calls++;
        return Success(page(nextOffset: '', isEnd: true));
      }

      await ReplyGrpc.loadMainListFilteredPages(offset: null, fetchPage: fetch);
      expect(calls, 1, reason: 'nextOffset 为空且 isEnd 时不续拉');
    });

    test('请求失败（非 Success）⇒ 原样返回，不吞错误也不续拉', () async {
      var calls = 0;
      final result = await ReplyGrpc.loadMainListFilteredPages(
        offset: null,
        fetchPage: (offset) async {
          calls++;
          return const Error('boom', code: -352);
        },
      );

      expect(calls, 1);
      expect(result, isA<Error>());
      expect(result.dataOrNull, isNull);
    });
  });

  group('推荐项 owner/stat 坏样本不打断整条流', () {
    test('owner/stat 缺失 ⇒ 空对象，字段为 null', () {
      // 只让 owner/stat 缺失：其余必填字段（title/duration）按服务端常态给值，
      // 否则先撞的是 title/duration 的类型错误，测不到空安全本身。
      final item = RcmdVideoItemModel.fromJson({
        'id': 1,
        'bvid': 'BV1xx411c7mD',
        'title': '标题',
        'duration': 12,
      });

      expect(item.owner.mid, isNull);
      expect(item.owner.name, isNull);
      expect(item.stat.view, isNull);
      expect(item.stat.like, isNull);
      expect(item.stat.danmu, isNull);
    });

    test('owner/stat 显式 null 与类型错（字符串）⇒ 不抛 TypeError', () {
      final item = RcmdVideoItemModel.fromJson({
        'owner': null,
        'stat': 'broken',
        'title': '标题',
        'duration': 12,
      });

      expect(item.owner.mid, isNull);
      expect(item.stat.view, isNull);
    });

    test('owner/stat 为 {} ⇒ 字段全 null', () {
      final item = RcmdVideoItemModel.fromJson({
        'owner': <String, dynamic>{},
        'stat': <String, dynamic>{},
        'title': '标题',
        'duration': 12,
        'rcmd_reason': <String, dynamic>{'content': '热门推荐'},
      });

      expect(item.owner.name, isNull);
      expect(item.stat.danmu, isNull);
      expect(item.rcmdReason, '热门推荐');
    });

    test('正常样本仍完整解析（坏样本兜底没吃掉好数据）', () {
      final item = RcmdVideoItemModel.fromJson({
        'id': 42,
        'bvid': 'BV1xx411c7mD',
        'title': '标题',
        'duration': 12,
        'owner': {'mid': 7, 'name': 'UP主'},
        'stat': {'view': 100, 'like': 9, 'danmaku': 3},
        'is_followed': 1,
      });

      expect(item.aid, 42);
      expect(item.bvid, 'BV1xx411c7mD');
      expect(item.owner.mid, 7);
      expect(item.owner.name, 'UP主');
      expect(item.stat.view, 100);
      expect(item.stat.like, 9);
      expect(item.stat.danmu, 3);
      expect(item.isFollowed, isTrue);
    });
  });

  group('推荐项 title/duration/rcmd_reason 也不再抛', () {
    test('title/duration 缺失或类型错 ⇒ 空串 / -1，不抛', () {
      final missing = RcmdVideoItemModel.fromJson({});
      expect(missing.title, '');
      expect(missing.duration, -1);

      final wrong = RcmdVideoItemModel.fromJson({
        'title': 123,
        'duration': 12.5,
      });
      expect(wrong.title, '');
      expect(wrong.duration, -1);
    });

    test('rcmd_reason 为字符串/null/map ⇒ 分别 null/null/content', () {
      expect(
        RcmdVideoItemModel.fromJson({'rcmd_reason': '坏'}).rcmdReason,
        isNull,
      );
      expect(
        RcmdVideoItemModel.fromJson({'rcmd_reason': null}).rcmdReason,
        isNull,
      );
      expect(
        RcmdVideoItemModel.fromJson({
          'rcmd_reason': {'content': '热门推荐'},
        }).rcmdReason,
        '热门推荐',
      );
    });
  });

  group('字号缩放读出口 clamp', () {
    test('区间 [0.8, 2.0] 内原值通过', () {
      expect(MyApp.minTextScale, 0.8);
      expect(MyApp.maxTextScale, 2.0);
      expect(MyApp.clampTextScale(1.0), 1.0);
      expect(MyApp.clampTextScale(0.85), 0.85);
      expect(MyApp.clampTextScale(1.6), 1.6);
      expect(MyApp.clampTextScale(MyApp.minTextScale), 0.8);
      expect(MyApp.clampTextScale(MyApp.maxTextScale), 2.0);
    });

    test('越界值夹到边界（存量 3.0 / 0.5 不会全站崩）', () {
      expect(MyApp.clampTextScale(3.0), 2.0);
      expect(MyApp.clampTextScale(100), 2.0);
      expect(MyApp.clampTextScale(0.5), 0.8);
    });

    test('非法值（0/负数/NaN/Infinity）回落 1.0', () {
      expect(MyApp.clampTextScale(0), 1.0);
      expect(MyApp.clampTextScale(-1), 1.0);
      expect(MyApp.clampTextScale(double.nan), 1.0);
      expect(MyApp.clampTextScale(double.infinity), 1.0);
      expect(MyApp.clampTextScale(double.negativeInfinity), 1.0);
    });
  });
}

/// 内存版 `Box`：只实现 `Pref` 读取路径用到的成员。
class FakeBox<T> implements Box<T> {
  FakeBox(this.name);

  @override
  final String name;

  final Map<dynamic, T> data = {};

  @override
  bool get isOpen => true;

  @override
  bool get lazy => false;

  @override
  String? get path => null;

  @override
  Iterable<dynamic> get keys => data.keys;

  @override
  Iterable<T> get values => data.values;

  @override
  int get length => data.length;

  @override
  bool get isEmpty => data.isEmpty;

  @override
  bool get isNotEmpty => data.isNotEmpty;

  @override
  Map<dynamic, T> toMap() => Map<dynamic, T>.from(data);

  @override
  bool containsKey(dynamic key) => data.containsKey(key);

  @override
  T? get(dynamic key, {T? defaultValue}) =>
      data.containsKey(key) ? data[key] : defaultValue;

  @override
  Future<void> put(dynamic key, T value) async {
    data[key] = value;
  }

  @override
  Future<void> putAll(Map<dynamic, T> entries) async {
    data.addAll(entries);
  }

  @override
  Future<void> delete(dynamic key) async {
    data.remove(key);
  }

  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    for (final key in keys) {
      data.remove(key);
    }
  }

  @override
  Future<int> clear() async {
    final count = data.length;
    data.clear();
    return count;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FakeBox.${invocation.memberName} 未实现');
}
