import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const akamaiVideo =
      'https://upos-hz-mirrorakam.akamaized.net/upgcxcode/01/video.m4s?x=1';
  const akamaiAudio =
      'https://upos-hz-mirrorakam.akamaized.net/upgcxcode/02/audio.m4s?x=2';
  const cosVideo =
      'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/01/video.m4s?x=1';
  const cosAudio =
      'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/02/audio.m4s?x=2';

  test('both tracks on Akamai need bounded range', () {
    expect(
      VideoUtils.needsAkamaiBoundedRange(akamaiVideo, akamaiAudio),
      isTrue,
    );
  });

  test('video-only Akamai needs bounded range', () {
    expect(VideoUtils.needsAkamaiBoundedRange(akamaiVideo, null), isTrue);
    expect(VideoUtils.needsAkamaiBoundedRange(akamaiVideo, ''), isTrue);
  });

  test('mixed hosts do not enable the option', () {
    expect(
      VideoUtils.needsAkamaiBoundedRange(akamaiVideo, cosAudio),
      isFalse,
    );
    expect(
      VideoUtils.needsAkamaiBoundedRange(cosVideo, akamaiAudio),
      isFalse,
    );
    expect(
      VideoUtils.needsAkamaiBoundedRange(cosVideo, cosAudio),
      isFalse,
    );
  });

  test('audio-only playback checks the actual audio track', () {
    expect(
      VideoUtils.needsAkamaiBoundedRange(
        cosVideo,
        akamaiAudio,
        onlyAudio: true,
      ),
      isTrue,
    );
    expect(
      VideoUtils.needsAkamaiBoundedRange(
        akamaiVideo,
        cosAudio,
        onlyAudio: true,
      ),
      isFalse,
    );
    expect(
      VideoUtils.needsAkamaiBoundedRange(
        akamaiVideo,
        null,
        onlyAudio: true,
      ),
      isTrue,
    );
  });
}
