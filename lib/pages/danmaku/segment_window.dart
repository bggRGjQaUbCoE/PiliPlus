/// Retain the current segment and its neighbours. Each request owns its map;
/// identity distinguishes a late reply after seeking away and back.
class SegmentWindow<T> {
  final _segments = <int, Map<int, List<T>>>{};
  int? _current;

  bool moveTo(int segment) {
    if (_current == segment) return false;
    _current = segment;
    _segments.removeWhere((key, _) => (key - segment).abs() > 1);
    return true;
  }

  Map<int, List<T>>? operator [](int segment) => _segments[segment];
  Map<int, List<T>> begin(int segment) => _segments[segment] = {};
  void remove(int segment) => _segments.remove(segment);
  void clear() => _segments.clear();
}
