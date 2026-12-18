import 'package:PiliPlus/plugin/pl_player/utils/http_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const video = 'https://example.org/video.m4s';
  const audio = 'http://example.org/audio.m4s';

  test('disabling ranged playback leaves both URLs unchanged', () {
    for (final url in [video, audio]) {
      expect(httpRangeOptions(url, enabled: false), isNull);
    }
  });

  test('live streams and local sources keep their original options', () {
    expect(httpRangeOptions(video, enabled: true, isLive: true), isNull);
    for (final url in [
      'file:///video.mp4',
      '/cache/audio.m4s',
      'content://local',
    ]) {
      expect(httpRangeOptions(url, enabled: true), isNull);
    }
  });

  for (final url in [video, audio]) {
    test('request bounds survive loadfile option parsing for $url', () {
      final extras = httpRangeOptions(url, enabled: true)!;
      // media_kit joins loadfile options with commas. The nested AVOptions
      // need to remain a single, length-prefixed value.
      final parts = extras['stream-lavf-o']!.split('%');
      expect(parts, hasLength(3));
      expect(parts.first, isEmpty);
      expect(int.parse(parts[1]), parts.last.length);
      final params = Map.fromEntries(
        parts.last.split(',').map((option) {
          final pair = option.split('=');
          return MapEntry(pair.first, int.parse(pair.last));
        }),
      );
      expect(params['request_size'], inInclusiveRange(1, 512 * 1024));
      expect(
        params['short_seek_size'],
        greaterThanOrEqualTo(params['request_size']!),
      );
      expect(params['multiple_requests'], 1);
    });
  }
}
