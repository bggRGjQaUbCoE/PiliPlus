import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/models/background_audio_mode.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

/// Temporary track selection for one trip to the background. Never changes the
/// user's "听视频" preference, which also controls how the next item is opened.
class BackgroundAudio {
  BackgroundAudio(this.onChanged, {Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final void Function() onChanged;
  final Connectivity _connectivity;
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _active = false;
  bool _disabledVideo = false;

  static bool _isCellular(List<ConnectivityResult> networks) =>
      networks.contains(ConnectivityResult.mobile) &&
      !networks.contains(ConnectivityResult.wifi) &&
      !networks.contains(ConnectivityResult.ethernet);

  void enter(BackgroundAudioMode mode) {
    if (mode == .off || _timer != null) return;
    // Avoid dropping the picture for a quick app switch.
    _timer = Timer(const Duration(seconds: 3), () {
      if (mode == .always) {
        _setActive(true);
      } else {
        _watchNetwork();
      }
    });
  }

  Future<void> _watchNetwork() async {
    // The broadcast stream may already have listeners. Take a snapshot too,
    // but never let an old result override a newer event or a foreground return.
    var receivedEvent = false;
    final session = _timer;
    _subscription = _connectivity.onConnectivityChanged.listen(
      (networks) {
        receivedEvent = true;
        _updateNetwork(networks);
      },
      onError: (Object _) {},
    );
    try {
      final current = await _connectivity.checkConnectivity();
      if (!receivedEvent && session == _timer) {
        _updateNetwork(current);
      }
    } catch (_) {
      // Keep listening for the next connectivity change.
    }
  }

  void _updateNetwork(List<ConnectivityResult> networks) {
    if (networks.contains(ConnectivityResult.none)) return;
    _setActive(_isCellular(networks));
  }

  void _setActive(bool active) {
    if (active == _active) return;
    _active = active;
    onChanged();
  }

  /// Returns an mpv video track selection only when a change is necessary.
  String? selectVideo({
    required bool canSwitch,
    required bool inPip,
    required bool hasVideo,
  }) {
    if (!canSwitch) {
      _disabledVideo = false;
    } else if (_active && !inPip) {
      // File-local mpv options reset on autoplay and reconnect.
      if (hasVideo) {
        _disabledVideo = true;
        return 'no';
      }
    } else if (_disabledVideo) {
      _disabledVideo = false;
      return 'auto';
    }
    return null;
  }

  void leave() {
    dispose();
    _setActive(false);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    _subscription?.cancel();
    _subscription = null;
  }
}
