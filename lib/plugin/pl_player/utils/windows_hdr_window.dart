import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';

class WindowsHdrDisplayInfo {
  const WindowsHdrDisplayInfo({
    required this.hdrEnabled,
    required this.maxLuminance,
    required this.maxFullFrameLuminance,
    required this.minLuminance,
  });

  final bool hdrEnabled;
  final double maxLuminance;
  final double maxFullFrameLuminance;
  final double minLuminance;

  int? get validTargetPeak {
    if (!hdrEnabled || !maxLuminance.isFinite) return null;
    if (maxLuminance < 250 || maxLuminance > 10000) return null;
    return maxLuminance.round();
  }
}

/// Renders native 10-bit PQ/BT.2020 HDR (`vo=gpu-next`) into an embedded Win32
/// child HWND placed directly behind Flutter's DirectComposition view.
/// Flutter punches a transparent hole in the video rect so danmaku, subtitles,
/// and UI controls stay composited on top of true hardware HDR video.
class WindowsHdrWindow {
  WindowsHdrWindow(this.player, this.onExit);

  static const _channel = MethodChannel('com.example.piliplus/windows_hdr');

  static Future<WindowsHdrDisplayInfo?> queryDisplayHdrInfo() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getDisplayHdrInfo',
      );
      if (res == null) return null;
      return WindowsHdrDisplayInfo(
        hdrEnabled: res['hdrEnabled'] == true,
        maxLuminance: (res['maxLuminance'] as num?)?.toDouble() ?? 0,
        maxFullFrameLuminance:
            (res['maxFullFrameLuminance'] as num?)?.toDouble() ?? 0,
        minLuminance: (res['minLuminance'] as num?)?.toDouble() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<int> ensureHdrHost() async {
    try {
      return await _channel.invokeMethod<int>('ensureHdrHost') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> setHdrRect({
    required int x,
    required int y,
    required int width,
    required int height,
    required bool visible,
  }) async {
    try {
      await _channel.invokeMethod<void>('setHdrRect', {
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'visible': visible,
      });
    } catch (_) {}
  }

  static Future<void> hideHdrHost() async {
    try {
      await _channel.invokeMethod<void>('hideHdrHost');
    } catch (_) {}
  }

  final NativePlayer player;
  final void Function(bool failed) onExit;

  static const _options = {
    'gpu-api': 'd3d11',
    'gpu-context': 'd3d11',
    'd3d11-output-format': 'rgb10_a2',
    'd3d11-output-csp': 'auto',
    'target-colorspace-hint': 'auto',
    'hdr-compute-peak': 'yes',
    'tone-mapping': 'auto',
    'tone-mapping-param': 'default',
    'gamut-mapping-mode': 'auto',
    'keepaspect': 'yes',
    'background-color': '#000000',
    'glsl-shaders': '',
  };

  final _previous = <String, String>{};
  Timer? _timer;
  bool _closed = false;
  int _missingOutputChecks = 0;

  int? _lastX;
  int? _lastY;
  int? _lastW;
  int? _lastH;
  bool? _lastVisible;
  int _activeHoleToken = 0;

  bool get _alive => !_closed && !player.disposed;

  int claimHoleToken() => ++_activeHoleToken;

  void releaseHoleToken(int token) {
    if (_activeHoleToken == token) {
      syncRect(0, 0, 0, 0, visible: false, force: true);
    }
  }

  Future<void> open({WindowsHdrDisplayInfo? displayInfo}) async {
    try {
      displayInfo ??= await queryDisplayHdrInfo();
      if (!_alive) return;
      if (displayInfo != null && !displayInfo.hdrEnabled) {
        close(failed: true);
        return;
      }
      final hwnd = await ensureHdrHost();
      if (!_alive) return;
      if (hwnd == 0) {
        close(failed: true);
        return;
      }
      final options = <String, String>{
        ..._options,
        'wid': hwnd.toString(),
        'target-peak': displayInfo?.validTargetPeak?.toString() ?? 'auto',
      };
      for (final option in options.entries) {
        _previous[option.key] = player.getProperty(option.key);
        player.setProperty(option.key, option.value);
      }
      await player.command(const ['set', 'vo', 'gpu-next']);
      if (!_alive) return;
      if (player.getProperty('vo') != 'gpu-next') {
        close(failed: true);
        return;
      }
      _timer = Timer.periodic(const Duration(milliseconds: 400), _check);
    } catch (_) {
      close(failed: true);
    }
  }

  void syncRect(
    int x,
    int y,
    int width,
    int height, {
    required bool visible,
    bool force = false,
  }) {
    if (!_alive) return;
    if (!force &&
        _lastX == x &&
        _lastY == y &&
        _lastW == width &&
        _lastH == height &&
        _lastVisible == visible) {
      return;
    }
    _lastX = x;
    _lastY = y;
    _lastW = width;
    _lastH = height;
    _lastVisible = visible;
    unawaited(
      setHdrRect(x: x, y: y, width: width, height: height, visible: visible),
    );
  }

  void _check(Timer timer) {
    if (!_alive) {
      timer.cancel();
      return;
    }
    if (player.getProperty('vo') != 'gpu-next') {
      close();
      return;
    }
    final gamma = player.getProperty('video-target-params/gamma');
    if (player.getProperty('current-vo') == 'gpu-next' &&
        (gamma == 'pq' || gamma == 'hlg') &&
        player.getProperty('video-target-params/primaries') == 'bt.2020') {
      _missingOutputChecks = 0;
    } else if (_lastVisible == true &&
        !player.state.buffering &&
        ++_missingOutputChecks >= 15) {
      close(failed: true);
    }
  }

  void close({bool failed = false}) {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    unawaited(hideHdrHost());
    if (player.disposed) return;
    if (player.getProperty('vo') != 'libmpv') {
      player.setProperty('vo', 'libmpv');
    }
    player.setProperty('wid', _previous.remove('wid') ?? '0');
    for (final option in _previous.entries) {
      player.setProperty(option.key, option.value);
    }
    onExit(failed);
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    unawaited(hideHdrHost());
  }
}

/// Punches a transparent hole (`BlendMode.clear`) directly through Flutter's
/// DirectComposition surface so the embedded HDR child HWND behind it shows
/// through while keeping danmaku, subtitles, and controls composited on top.
class WindowsEmbeddedHdrPunchHole extends StatefulWidget {
  const WindowsEmbeddedHdrPunchHole({
    required this.hdrWindow,
    super.key,
  });

  final WindowsHdrWindow hdrWindow;

  @override
  State<WindowsEmbeddedHdrPunchHole> createState() =>
      _WindowsEmbeddedHdrPunchHoleState();
}

class _WindowsEmbeddedHdrPunchHoleState
    extends State<WindowsEmbeddedHdrPunchHole>
    with WidgetsBindingObserver {
  bool _syncScheduled = false;
  bool _forceNextSync = false;
  late int _holeToken;
  Timer? _settleTimer;

  @override
  void initState() {
    super.initState();
    _holeToken = widget.hdrWindow.claimHoleToken();
    WidgetsBinding.instance.addObserver(this);
    _scheduleSync(force: true);
  }

  @override
  void didUpdateWidget(covariant WindowsEmbeddedHdrPunchHole oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hdrWindow != widget.hdrWindow) {
      oldWidget.hdrWindow.releaseHoleToken(_holeToken);
      _holeToken = widget.hdrWindow.claimHoleToken();
    }
    _scheduleSync(force: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleSync();
  }

  @override
  void didChangeMetrics() {
    _scheduleSync(force: true);
    _settleTimer?.cancel();
    _settleTimer = Timer(const Duration(milliseconds: 120), () {
      _scheduleSync(force: true);
    });
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.hdrWindow.releaseHoleToken(_holeToken);
    super.dispose();
  }

  void _scheduleSync({bool force = false}) {
    if (force) _forceNextSync = true;
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      final shouldForce = _forceNextSync;
      _forceNextSync = false;
      _syncNow(force: shouldForce);
    });
  }

  void _syncNow({bool force = false}) {
    if (!mounted) return;
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final renderObject = context.findRenderObject();
    if (!tickerEnabled || renderObject is! RenderBox || !renderObject.hasSize) {
      widget.hdrWindow.syncRect(0, 0, 0, 0, visible: false, force: force);
      return;
    }
    final size = renderObject.size;
    if (size.width < 2 || size.height < 2) {
      widget.hdrWindow.syncRect(0, 0, 0, 0, visible: false, force: force);
      return;
    }
    final rect = MatrixUtils.transformRect(
      renderObject.getTransformTo(null),
      Offset.zero & size,
    );
    final dpr = View.of(context).devicePixelRatio;
    widget.hdrWindow.syncRect(
      (rect.left * dpr).round(),
      (rect.top * dpr).round(),
      (rect.width * dpr).round(),
      (rect.height * dpr).round(),
      visible: true,
      force: force,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _scheduleSync(force: true);
        return CustomPaint(
          painter: _ClearHolePainter(onPaint: _scheduleSync),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _ClearHolePainter extends CustomPainter {
  const _ClearHolePainter({required this.onPaint});

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..blendMode = BlendMode.clear,
    );
    onPaint();
  }

  @override
  bool shouldRepaint(covariant _ClearHolePainter oldDelegate) => false;
}
