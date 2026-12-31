import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/utils/android_hdr_output.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class AndroidHdrSurface extends StatefulWidget {
  const AndroidHdrSurface({required this.output, this.aspectRatio, super.key});
  final AndroidHdrOutput output;
  final double? aspectRatio;

  @override
  State<AndroidHdrSurface> createState() => _AndroidHdrSurfaceState();
}

class _AndroidHdrSurfaceState extends State<AndroidHdrSurface>
    with WidgetsBindingObserver {
  MethodChannel? _channel;
  int? _wid;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _waitForSurface();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_wid == null) _waitForSurface();
  }

  void _waitForSurface() {
    _timeout?.cancel();
    // Android can destroy the Surface while the screen is off.
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      return;
    }
    _timeout = Timer(const Duration(seconds: 5), () {
      widget.output.onFailure('原生视频画面创建超时');
    });
  }

  Future<void> _listen(int id) async {
    if (!mounted) return;
    final channel = MethodChannel('${AndroidHdrOutput.viewType}/$id');
    _channel = channel
      ..setMethodCallHandler((call) async {
        final wid = call.arguments as int;
        if (call.method == 'available') {
          _timeout?.cancel();
          _wid = wid;
          widget.output.attach(wid, hideSurface: () => _hide(channel, wid));
        } else if (call.method == 'lost' && wid == _wid) {
          widget.output.detach(wid);
          _wid = null;
          _waitForSurface();
        }
      });
    try {
      await channel.invokeMethod<void>('listen');
    } catch (_) {
      if (mounted) widget.output.onFailure('无法连接原生视频画面');
    }
  }

  Future<void> _hide(MethodChannel channel, int wid) async {
    _timeout?.cancel();
    if (_wid != wid) return;
    _wid = null;
    try {
      await channel.invokeMethod<void>('hide', wid);
    } on MissingPluginException {
      // The platform view was already disposed.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeout?.cancel();
    if (_wid case final wid?) widget.output.detach(wid);
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final video = widget.output.params;
    final height = (video.dh ?? video.h!) / dpr;
    return SizedBox(
      width: widget.aspectRatio == null
          ? (video.dw ?? video.w!) / dpr
          : height * widget.aspectRatio!,
      height: height,
      child: PlatformViewLink(
        viewType: AndroidHdrOutput.viewType,
        surfaceFactory: (_, controller) => AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: const {},
          hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        ),
        // Texture or virtual-display composition would tone-map the surface.
        onCreatePlatformView: (params) =>
            PlatformViewsService.initExpensiveAndroidView(
                id: params.id,
                viewType: params.viewType,
                layoutDirection: TextDirection.ltr,
              )
              ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
              ..addOnPlatformViewCreatedListener(_listen)
              ..create(),
      ),
    );
  }
}
