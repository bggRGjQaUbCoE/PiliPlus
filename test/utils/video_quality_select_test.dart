import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter_test/flutter_test.dart';

PlayUrlModel _playUrl(List<VideoQuality> videoIds) => PlayUrlModel.fromJson({
  'dash': {
    'duration': 0,
    'video': [
      for (final id in videoIds)
        {
          'id': id.code,
          'codecs': VideoDecodeFormatType.AV1.codes.first,
        },
    ],
  },
  'accept_quality': [
    for (final id in videoIds) id.code,
  ],
  'support_formats': [
    for (final id in videoIds)
      {
        'quality': id.code,
        'codecs': VideoDecodeFormatType.AV1.codes,
      },
  ],
});

VideoItem _track(int id, String? codec) => VideoItem(
  id: id,
  quality: VideoQuality.fromCode(id),
  codecs: codec,
);

void main() {
  const order = <VideoDecodeFormatType>[.AV1, .HEVC, .AVC];

  test('prefer an actual AV1 track omitted from support_formats', () {
    final av1 = _track(116, 'av01.0.08M.08');
    final videos = [_track(116, 'hev1')]..merge([av1]);
    final selected = VideoUtils.findTargetVideo(
      videos,
      116,
      [116],
      [
        FormatItem(quality: 116, codecs: ['hev1']),
      ],
      order,
    );
    expect(selected.$3, VideoDecodeFormatType.AV1);
    expect(selected.$4, same(av1));
    expect(VideoUtils.tracksForQuality(videos, 116).length, 2);
  });

  test('automatic fallback stays at requested quality and is not sticky', () {
    final hevc = _track(116, 'hvc1');
    final av1 = _track(80, 'av01');
    final videos = [_track(116, 'avc1'), hevc, _track(80, 'hev1'), av1];
    final selected = VideoUtils.findTargetVideo(
      videos,
      116,
      [116, 80],
      [
        FormatItem(quality: 116, codecs: ['av01']),
      ],
      order,
    );
    expect(selected.$1, 116);
    expect(selected.$3, VideoDecodeFormatType.HEVC);
    expect(selected.$4, same(hevc));
    expect(VideoUtils.selectTrack(videos, 80, order).$2, same(av1));
    expect(
      VideoUtils.selectTrack(videos, 80, order, manual: .HEVC).$2,
      same(videos[2]),
    );
    expect(
      VideoUtils.selectTrack(videos, 116, order, manual: .AV1).$2,
      same(hevc),
    );
  });

  test('missing quality and unknown codec do not fabricate a match', () {
    final fallback = _track(80, null);
    final selected = VideoUtils.findTargetVideo(
      [_track(120, 'av01'), fallback],
      116,
      [120, 116, 80],
      [],
      order,
    );
    expect(selected.$1, 80);
    expect(selected.$2.quality, 80);
    expect(selected.$3, isNull);
    expect(selected.$4, same(fallback));
  });

  test('find target quality', () {
    final playUrl = _playUrl(VideoQuality.values);
    final dash = playUrl.dash!;
    final preferQa = VideoQuality.high1080.code;
    final (
      int targetQuality,
      FormatItem targetFormat,
      VideoDecodeFormatType? targetDecode,
      VideoItem targetVideo,
    ) = VideoUtils.findTargetVideo(
      dash.video!,
      preferQa,
      playUrl.acceptQuality,
      playUrl.supportFormats!,
      [.AV1],
    );
    expect(targetQuality, preferQa);
  });

  test('find closest quality', () {
    final playUrl = _playUrl(
      VideoQuality.values.toList()..remove(VideoQuality.high1080plus),
    );
    final dash = playUrl.dash!;
    final preferQa = VideoQuality.high1080plus.code;
    final (
      int targetQuality,
      FormatItem targetFormat,
      VideoDecodeFormatType? targetDecode,
      VideoItem targetVideo,
    ) = VideoUtils.findTargetVideo(
      dash.video!,
      preferQa,
      playUrl.acceptQuality,
      playUrl.supportFormats!,
      [.AV1],
    );
    expect(targetQuality, VideoQuality.superResolution.code);
  });

  test('find closest quality', () {
    final playUrl = _playUrl([
      VideoQuality.dolbyVision,
      VideoQuality.high1080,
      VideoQuality.clear480,
    ]);
    final dash = playUrl.dash!;
    final preferQa = VideoQuality.speed240.code;
    final (
      int targetQuality,
      FormatItem targetFormat,
      VideoDecodeFormatType? targetDecode,
      VideoItem targetVideo,
    ) = VideoUtils.findTargetVideo(
      dash.video!,
      preferQa,
      playUrl.acceptQuality,
      playUrl.supportFormats!,
      [.AV1],
    );
    expect(targetQuality, VideoQuality.clear480.code);
  });
}
