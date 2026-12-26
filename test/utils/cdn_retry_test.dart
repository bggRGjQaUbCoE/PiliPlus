import 'package:PiliPlus/plugin/pl_player/models/cdn_retry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const url =
      'https://upos-sz-mirrorali.bilivideo.com:4483/upgcxcode/1?x=a%2bb';
  const alt = 'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/2';
  test('retry port 443 without re-encoding or mixing tracks', () {
    final r = CdnRetry(url, alt, [url, alt], [alt, url]);
    expect(
      r.advance(
        'tcp: Connection to tcp://upos-sz-mirrorali.bilivideo.com:4483 failed',
      ),
      isTrue,
    );
    expect(r.video, url.replaceFirst(':4483', ''));
    expect(r.audio, alt);
    expect(r.advance(''), isTrue);
    expect(r.video, alt);
    expect(r.advance(''), isFalse);
  });
  test(
    'no substitution on signed third-party hosts, live relays or local media',
    () {
      for (final source in [
        'https://example.com:4483/upgcxcode/1',
        'file:///x',
        'https://foo.mcdn.bilivideo.cn:4483/v1/resource/a',
      ]) {
        final retry = CdnRetry(source, null, [alt], []);
        expect(retry.advance(''), isTrue);
        expect(retry.video, source);
        expect(retry.advance(''), isFalse);
      }
    },
  );
  test('audio and video can fail on the same authority', () {
    final r = CdnRetry(url, url, [], []);
    expect(r.advance(''), isTrue);
    expect(r.video, r.audio);
    expect(r.advance(''), isFalse);
  });
}
