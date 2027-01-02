import 'dart:async';

/// Owned by one WebView. Slow platform calls must not queue more probes.
class CaptchaPolling {
  Timer? _poll;
  Timer? _fallback;
  bool _busy = false;

  bool get active => _poll != null;

  CaptchaPolling({
    required Future<void> Function(CaptchaPolling session) probe,
    required Future<void> Function() fallback,
  }) {
    _poll = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      if (_busy) return;
      _busy = true;
      try {
        await probe(this);
      } finally {
        _busy = false;
      }
    });
    _fallback = Timer(const Duration(seconds: 5), () async {
      try {
        await fallback();
      } catch (_) {
        // The native view may have closed while the reload was pending.
      }
    });
  }

  void stop() {
    _poll?.cancel();
    _poll = null;
    _fallback?.cancel();
    _fallback = null;
  }
}
