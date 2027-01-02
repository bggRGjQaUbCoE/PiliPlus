/// Checked only when playback needs this segment. No background timers.
class SegmentRetry {
  final _failures = <int, ({int delay, int until})>{};

  bool canRequest(int segment, int nowMs) =>
      nowMs >= (_failures[segment]?.until ?? 0);

  void failed(int segment, int nowMs) {
    final previous = _failures[segment]?.delay ?? 500;
    final delay = previous >= 15000 ? 30000 : previous * 2;
    _failures[segment] = (delay: delay, until: nowMs + delay);
  }

  void succeeded(int segment) => _failures.remove(segment);

  void retainAround(int segment) {
    _failures.removeWhere((key, _) => (key - segment).abs() > 1);
  }
}
