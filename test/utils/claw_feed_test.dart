import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/rcmd/claw/feed.dart';
import 'package:PiliPlus/pages/rcmd/claw/service.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row(int i) => {
  'id': i,
  'title': 'sample',
  'source_platform': 'bilibili',
  'bvid': IdUtils.av2bv(i),
  'cover_url': '//i0.hdslb.com/bfs/archive/example.jpg',
};
ClawCard card(int i) => ClawCard.parse(row(i), Object())!;
List<BaseRcmdVideoItemModel> feed() => List.generate(
  20,
  (i) => RcmdVideoItemModel.fromJson({
    ...row(100 + i),
    'goto': 'av',
    'duration': 90,
    'stat': <String, dynamic>{},
    'owner': <String, dynamic>{},
  }),
  growable: true,
).cast<BaseRcmdVideoItemModel>().toList();

void main() {
  test('mixed list is size stable, distinct, filtered, and preserves the first row', () {
    for (final ratio in [5, 10, 15, 20]) {
      final items = feed();
      final pool = ClawPool(random: Random(5))
        ..add([
          card(100),
          card(1),
          card(1),
          card(2),
          for (int i = 3; i < 24; i++) card(i),
        ])
        ..mix(items, ratio, [card(1)], (c) => c.recommendationId == 2);
      expect(items.length, 20);
      final picked = items.whereType<ClawCard>().toList();
      expect(picked.length, ratio ~/ 5);
      expect(items.take(2).whereType<ClawCard>(), isEmpty);
      expect(
        picked.every((c) => c.recommendationId >= 3 && c.recommendationId < 24),
        isTrue,
      );
      expect(items.map((c) => c.bvid).toSet(), hasLength(20));
      pool.add(picked);
      final next = feed();
      pool.mix(next, ratio, [], (_) => false);
      expect(next.whereType<ClawCard>().any(picked.contains), isFalse);
    }
  });
  test('empty pool and disabled mixing leave original data intact', () {
    final items = feed();
    final original = [...items];
    final pool = ClawPool()
      ..mix(items, 20, [], (_) => false)
      ..add([card(5)])
      ..mix(items, 0, [], (_) => false);
    expect(items, original);
    expect(pool.available, 1);
  });
  test(
    'reject unrelated sources, invalid BV IDs, and external cover hosts',
    () {
      for (final bad in [
        {'source_platform': 'youtube'},
        {'bvid': 'not a BV'},
        {'cover_url': 'https://example.org/x'},
        {'feedback_type': 'dislike'},
      ]) {
        expect(ClawCard.parse({...row(1), ...bad}, Object()), isNull);
      }
      expect(card(1).cover, startsWith('https://'));
      for (final url in [
        'http://example.org',
        'https://alice@example.org',
        'https://example.org?p=1',
      ]) {
        expect(() => ClawApi.address(url), throwsFormatException);
      }
    },
  );
  test('legacy server falls back once, keeps the login scoped to its own HTTP client', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var previews = 0;
    server.listen((req) async {
      final res = req.response;
      if (req.uri.path == '/api/auth/login') {
        await req.drain<void>();
        res.cookies.add(Cookie('obc_session', 'fixture'));
        res.write('{"ok":true}');
      } else {
        expect(req.cookies.map((c) => c.name).toList(), ['obc_session']);
        if (req.uri.path.endsWith('preview')) {
          previews++;
          res.statusCode = 404;
        } else {
          expect(req.uri.path, '/api/recommendations');
          res.write(
            jsonEncode({
              'items': [row(1)],
            }),
          );
        }
      }
      await res.close();
    });
    final api = ClawApi(ClawApi.address('http://127.0.0.1:${server.port}'));
    await api.login('fixture');
    expect((await api.read(badge: false)).single.rcmdReason, isNull);
    expect((await api.read(badge: true)).single.rcmdReason, 'Claw');
    expect(previews, 1);
  });
}
