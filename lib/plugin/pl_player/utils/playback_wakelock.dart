/// Coalesce visibility and playback callbacks without touching media state.
class PlaybackWakeLock {
  PlaybackWakeLock(this._toggle);

  final void Function(bool) _toggle;
  bool _held = false;

  void update({
    required bool visible,
    required bool playing,
    required bool audioOnly,
  }) {
    final enabled = visible && playing && !audioOnly;
    if (enabled == _held) return;
    _held = enabled;
    _toggle(enabled);
  }
}
