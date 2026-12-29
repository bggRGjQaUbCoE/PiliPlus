import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pili-wbi-test-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    Request();
  });
  tearDownAll(() async {
    Request.dio.close(force: true);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test(
    'share concurrent requests but fetch again when the cached day changes',
    () async {
      var calls = 0;
      Request.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final token = (++calls == 1 ? 'a' : 'b') * 32;
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'data': {
                    'wbi_img': {
                      'img_url': 'https://example.org/$token.png',
                      'sub_url': 'https://example.org/$token.png',
                    },
                  },
                },
              ),
            );
          },
        ),
      );
      final first = WbiSign.getWbiKeys();
      final concurrent = WbiSign.getWbiKeys();
      expect(await first, 'a' * 32);
      expect(await concurrent, 'a' * 32);
      expect(await WbiSign.getWbiKeys(), 'a' * 32);
      expect(calls, 1);

      // Same process, next day: expire the persisted entry only.
      await GStorage.localCache.put(
        LocalCacheKey.timeStamp,
        DateTime.now().subtract(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      final refreshed = await WbiSign.getWbiKeys();
      expect(calls, 2);
      expect(refreshed, 'b' * 32);
    },
  );
}
