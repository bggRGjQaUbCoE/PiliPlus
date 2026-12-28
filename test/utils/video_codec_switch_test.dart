import 'dart:io';

import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('piliplus-player-test-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('quality change from HEVC-only 1080p60 to AV1 + HEVC 1080p', () {
    final hevc60 = VideoItem(
      id: 116,
      quality: .high108060,
      codecs: 'hev1.1.6.L153',
    );
    final hevc30 = VideoItem(
      id: 80,
      quality: .high1080,
      codecs: 'hev1.1.6.L153',
    );
    final av1 = VideoItem(id: 80, quality: .high1080, codecs: 'av01.0.08M.08');
    final c = VideoDetailController()
      ..preferCodecs = [.AV1, .HEVC, .AVC]
      ..data = PlayUrlModel(dash: Dash(video: [hevc60, hevc30, av1]))
      ..currentDecodeFormats = .HEVC;
    expect(c.findVideoByQa(116, setCodecs: true), same(hevc60));
    final next = c.findVideoByQa(80, setCodecs: true);
    expect(next.codecs, av1.codecs);
    expect(c.currentDecodeFormats, VideoDecodeFormatType.AV1);
  });
}
