import 'dart:io';

import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/services/audio_handler.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 视频页退出后通知栏/mediaItem 清理（B2-10 / B2-19，issue #3744）。
///
/// `BaseAudioHandler` 是纯 Dart，可离线实例化；`enableBackgroundPlay`
/// 通过 setter 注入，不碰 Hive / Pref。
void main() {
  VideoPlayerServiceHandler newHandler({bool backgroundPlay = true}) {
    return VideoPlayerServiceHandler()
      ..enableBackgroundPlay = true
      ..clear() // 重置静态 _item / 去重状态
      ..enableBackgroundPlay = backgroundPlay;
  }

  Part part({int cid = 1, String title = 'p1'}) =>
      Part(cid: cid, part: title, duration: 30);

  group('B2-10 清理不受后台播放开关守卫', () {
    test('运行期关开关后 clear() 仍然清掉通知栏', () {
      final handler = newHandler()..onVideoDetailChange(part(), 1, 'heroA');
      expect(handler.mediaItem.value, isNotNull);

      handler
        ..enableBackgroundPlay =
            false // 运行期关开关
        ..clear();
      expect(handler.mediaItem.value, isNull);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });

    test('clear() 里没有 enableBackgroundPlay 守卫', () {
      // 源码级断言也守住回归（方法体不含 enableBackgroundPlay）。
      final source = File('lib/services/audio_handler.dart').readAsStringSync();
      final start = source.indexOf('void clear() {');
      expect(start, isNonNegative);
      final body = source.substring(start, source.indexOf('\n  }', start));
      expect(body, isNot(contains('enableBackgroundPlay')));
      expect(body, contains('mediaItem.add(null)'));
    });
  });

  group('B2-19 视频页退出后通知栏清空', () {
    test('运行期关开关后 onVideoDetailDispose 仍然清空', () {
      final handler = VideoPlayerServiceHandler()
        ..enableBackgroundPlay = true
        ..clear()
        ..onVideoDetailChange(part(), 1, 'heroA');
      expect(handler.mediaItem.value, isNotNull);

      handler
        ..enableBackgroundPlay = false
        ..onVideoDetailDispose('heroA');
      expect(handler.mediaItem.value, isNull);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });

    test('onVideoDetailDispose 清空最后一支时真的 clear()', () {
      final handler = newHandler()..onVideoDetailChange(part(), 1, 'heroA');
      expect(handler.mediaItem.value, isNotNull);

      handler.onVideoDetailDispose('heroA');
      expect(handler.mediaItem.value, isNull);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });

    test('还有别的 item 时只回退到最后一个，不清空', () {
      final handler = newHandler()
        ..onVideoDetailChange(part(cid: 1, title: 'a'), 1, 'heroA')
        ..onVideoDetailChange(part(cid: 2, title: 'b'), 2, 'heroB')
        ..onVideoDetailDispose('heroB');
      expect(handler.mediaItem.value?.id, '1heroA');
    });
  });
}
