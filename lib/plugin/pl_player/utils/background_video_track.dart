import 'dart:async';

// Own only tracks disabled by this policy, never manual audio-only mode.
class BackgroundVideoTrack {
  Timer? _delay;
  String? _restore;

  void reset() {
    _delay?.cancel();
    _delay = null;
    _restore = null;
  }

  void sync({
    required bool visible,
    required bool audioOnly,
    required bool playing,
    bool Function()? canDisable,
    required bool Function() eligible,
    required String Function(String) read,
    required void Function(String) select,
  }) {
    _delay?.cancel();
    _delay = null;
    if (audioOnly) {
      reset();
    } else if (visible || !eligible()) {
      final previous = _restore;
      reset();
      if (previous != null && read('vid') == 'no') select(previous);
    } else if (playing && _restore == null) {
      // Let transient app switches and PiP transitions settle first.
      _delay = Timer(const Duration(seconds: 2), () {
        _delay = null;
        if (!eligible() || canDisable?.call() == false) return;
        final video = read('vid');
        if ((int.tryParse(video) ?? 0) <= 0 ||
            (int.tryParse(read('aid')) ?? 0) <= 0) {
          return;
        }
        select('no');
        _restore = video;
      });
    }
  }
}
