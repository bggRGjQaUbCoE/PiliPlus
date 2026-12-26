/// Keep the original query bytes and only use mirrors supplied for this track.
class CdnRetry {
  static final _mirror = RegExp(
    r'^https://upos-[a-z0-9-]+\.bilivideo\.com(?::4483)?/upgcxcode/',
  );

  static String standardPort(String url) =>
      _mirror.firstMatch(url)?[0]?.contains(':4483/') == true
      ? url.replaceFirst(':4483/upgcxcode/', '/upgcxcode/')
      : url;

  static Iterable<String> _alternates(String url, Iterable<String> urls) sync* {
    if (!_mirror.hasMatch(url)) return;
    final seen = {url};
    for (final candidate in [url, ...urls]) {
      if (!_mirror.hasMatch(candidate)) continue;
      final mirror = standardPort(candidate);
      if (seen.add(mirror)) yield mirror;
    }
  }

  CdnRetry(
    this.video,
    this.audio,
    Iterable<String> videos,
    Iterable<String> audios,
  ) : _videos = _alternates(video, videos).iterator,
      _audios = _alternates(audio ?? '', audios).iterator;

  String video;
  String? audio;
  final Iterator<String> _videos, _audios;
  int _attempts = 0;

  String? _authority(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    return '${uri.host}:${uri.port}';
  }

  bool advance(String error) {
    if (_attempts >= 2) return false;
    final target = RegExp(r'tcp://([^/ ]+)').firstMatch(error)?.group(1);
    bool matches(String? url) =>
        target == null || (url != null && _authority(url) == target);
    final changeVideo = matches(video) && _videos.moveNext();
    final changeAudio = matches(audio) && _audios.moveNext();
    // Preserve a single ordinary reconnect on networks with no other mirrors.
    if (!changeVideo && !changeAudio) return _attempts++ == 0;
    if (changeVideo) video = _videos.current;
    if (changeAudio) audio = _audios.current;
    _attempts++;
    return true;
  }
}
