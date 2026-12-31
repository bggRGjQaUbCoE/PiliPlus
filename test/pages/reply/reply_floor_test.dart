import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/reply/reply_floor.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final requested = <int>[];
  late LoadingState<int?> Function(int id) respond;

  setUp(() {
    requested.clear();
    respond = Success.new;
    ReplyFloorBuilder.query = (reply) async {
      final id = reply.id.toInt();
      requested.add(id);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return respond(id);
    };
  });

  Future<void> pump(WidgetTester tester, Iterable<int> ids) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              for (final id in ids)
                ReplyFloorBuilder(
                  reply: ReplyInfo(id: Int64(id)),
                  builder: (floor) => Text('$id: $floor'),
                ),
            ],
          ),
        ),
      );

  // 缓存是全局的，每个测试用不同的 id
  Iterable<int> range(int start, int count) =>
      Iterable.generate(count, (i) => start + i);

  testWidgets('依次查询，间隔 150 ms，查到后缓存', (tester) async {
    await pump(tester, range(100, 5));
    await tester.pump(const Duration(milliseconds: 310));
    expect(requested, [100, 101]);

    await tester.pump(const Duration(seconds: 2));
    expect(requested, range(100, 5));
    expect(find.text('104: 104'), findsOneWidget);

    await pump(tester, []);
    await pump(tester, range(100, 5));
    expect(find.text('104: 104'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(requested, hasLength(5));
  });

  testWidgets('没轮到就滑走的不查', (tester) async {
    await pump(tester, range(200, 20));
    await tester.pump(const Duration(milliseconds: 160));
    await pump(tester, []);
    await tester.pump(const Duration(seconds: 5));
    expect(requested, [200]);
  });

  testWidgets('组件被复用时显示新评论的楼层', (tester) async {
    await pump(tester, [300]);
    await tester.pump(const Duration(milliseconds: 160));
    await pump(tester, [301]);
    // 这时只有 300 的结果返回了
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('301: null'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(requested, [300, 301]);
    expect(find.text('301: 301'), findsOneWidget);
  });

  testWidgets('单条评论查不到时不影响其他评论', (tester) async {
    respond = (id) => switch (id) {
      400 => const Error('没有该评论', code: 12006),
      401 => const Success(null),
      _ => Success(id),
    };
    await pump(tester, range(400, 4));
    await tester.pump(const Duration(seconds: 2));
    expect(requested, range(400, 4));
    expect(find.text('400: null'), findsOneWidget);
    expect(find.text('403: 403'), findsOneWidget);
  });

  for (final (name, start, error) in const [
    ('被限流', 500, Error('-412', code: -412)),
    ('断网', 600, Error('连接错误')),
  ]) {
    testWidgets('$name时暂停一分钟', (tester) async {
      respond = (_) => error;
      await pump(tester, range(start, 10));
      await tester.pump(const Duration(seconds: 50));
      final count = requested.length;
      expect(count, lessThan(5));

      // 滑走再滑回来也不会提前恢复
      await pump(tester, []);
      await pump(tester, range(start, 10));
      await tester.pump(const Duration(seconds: 5));
      expect(requested, hasLength(count));

      respond = Success.new;
      await tester.pump(const Duration(seconds: 15));
      expect(find.text('${start + 9}: ${start + 9}'), findsOneWidget);
    });
  }
}
