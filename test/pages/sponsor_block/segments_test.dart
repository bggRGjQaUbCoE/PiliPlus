import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Response response(int status, [List<Object>? data]) => Response(
    requestOptions: RequestOptions(path: '/skipSegments'),
    statusCode: status,
    data: data,
  );

  Map<String, dynamic> segment(Object? cid) => {
    'cid': ?cid,
    'category': 'sponsor',
    'segment': [1, 3],
    'UUID': 'part-$cid',
  };

  test('only a matching CID is accepted from a BV-wide fallback', () async {
    final calls = <bool>[];
    final result = await SponsorBlock.loadSegments(7, (withCid) async {
      calls.add(withCid);
      return withCid
          ? response(503)
          : response(200, [segment(null), segment('8'), segment(7)]);
    });
    expect(calls, [true, false]);
    expect(result.data.single.cid, '7');
  });

  test(
    'scoped requests allow legacy untagged segments but not a wrong CID',
    () async {
      final result = await SponsorBlock.loadSegments(7, (withCid) async {
        expect(withCid, isTrue);
        return response(200, [segment(null), segment('8'), segment('7')]);
      });
      expect(result.data.map((e) => e.cid), [null, '7']);
    },
  );

  test(
    '404 and throttling are not retried; repeated 5xx stops at two attempts',
    () async {
      for (final status in [404, 429, 502]) {
        var calls = 0;
        final result = await SponsorBlock.loadSegments(7, (_) async {
          calls++;
          return response(status);
        });
        expect(result.isSuccess, isFalse);
        expect(calls, status == 502 ? 2 : 1);
      }
    },
  );
}
