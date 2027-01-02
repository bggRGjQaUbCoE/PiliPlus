import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';

/// Prefer the lowest compatible cadence at the same resolution. Never request
/// a low UI refresh rate, or switch when the display is already compatible.
double? matchRefreshRate(
  double fps,
  DisplayMode active,
  List<DisplayMode> modes, {
  double? requested,
}) {
  if (!fps.isFinite || fps < 15 || fps > 144) return null;
  bool matches(double hz) {
    final n = (hz / fps).round();
    return n > 0 && (n * fps - hz).abs() <= hz * 0.002;
  }

  if (!active.refreshRate.isFinite || active.refreshRate <= 0) return null;
  if (matches(active.refreshRate)) {
    // An already applied hint must survive compatible speed changes.
    return requested == active.refreshRate ? requested : null;
  }
  double? best;
  for (final mode in modes) {
    final hz = mode.refreshRate;
    if (mode.width == active.width &&
        mode.height == active.height &&
        hz >= 47 &&
        hz <= 144 &&
        matches(hz) &&
        (best == null || hz < best)) {
      best = hz;
    }
  }
  return best;
}

class VideoRefresh {
  static const _channel = MethodChannel('piliplus/video-rate');
  static int _revision = 0;
  static double? _requested;
  static bool _mayOwn = false;
  static bool _available = true;
  static void Function()? onChange;

  static void bind(void Function()? listener) {
    onChange = listener;
    _available = true;
    _channel.setMethodCallHandler(
      listener == null
          ? null
          : (call) async {
              if (call.method != 'availability') return;
              _available = call.arguments == true;
              if (!_available) {
                // Android already revoked the hint when the window left the foreground.
                _revision++;
                _requested = null;
                _mayOwn = false;
              }
              listener();
            },
    );
  }

  static bool allowed({
    required bool enabled,
    required String? preference,
    required bool pip,
  }) =>
      _available &&
      enabled &&
      !pip &&
      (preference == null || preference == DisplayMode.auto.toString());

  static Future<void> update(double? fps) async {
    final revision = ++_revision;
    if (!_available) fps = null;
    try {
      double? next;
      if (fps != null) {
        final active = await FlutterDisplayMode.active;
        if (revision != _revision) return;
        final modes = await FlutterDisplayMode.supported;
        if (revision != _revision) return;
        next = matchRefreshRate(fps, active, modes, requested: _requested);
      }
      if (next == null ? !_mayOwn : next == _requested) return;
      // A release must also cover a request whose reply has not arrived yet.
      _requested = null;
      _mayOwn = next != null;
      final accepted = await _channel.invokeMethod<bool>(
        next == null ? 'release' : 'request',
        next,
      );
      if (revision != _revision) return;
      _requested = accepted == true ? next : null;
      _mayOwn = _requested != null;
    } on PlatformException {
      if (revision != _revision) return;
      if (fps != null && _mayOwn) {
        await update(null);
      } else {
        _mayOwn = true;
      }
    } on MissingPluginException {
      if (revision != _revision) return;
      _requested = null;
      _mayOwn = false;
    }
  }
}
