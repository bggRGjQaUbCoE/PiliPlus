/// Per-file mpv options for HTTP(S) video and audio on demand.
Map<String, String>? httpRangeOptions(
  String url, {
  required bool enabled,
  bool isLive = false,
}) {
  if (!enabled ||
      isLive ||
      !(url.startsWith('https://') || url.startsWith('http://'))) {
    return null;
  }

  const bytes = 512 * 1024;
  const options =
      'request_size=$bytes,short_seek_size=$bytes,multiple_requests=1';
  // Quote the nested commas for media_kit's loadfile option list.
  return {'stream-lavf-o': '%${options.length}%$options'};
}
