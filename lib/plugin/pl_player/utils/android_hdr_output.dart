import 'dart:async';

import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// media_kit_video consults this getter on every videoParams event before
/// rebinding its SurfaceTexture. Only the active SurfaceView may own wid.
class AndroidHdrConfiguration extends VideoControllerConfiguration {
  AndroidHdrConfiguration({required super.hwdec})
    : super(androidAttachSurfaceAfterVideoParameters: false);

  bool _direct = false;

  @override
  String get vo => _direct ? 'null' : 'gpu';
}

class AndroidHdrOutput {
  AndroidHdrOutput(this.controller, this.params, this.onFailure);

  static const viewType = 'com.example.piliplus/android_hdr';
  static const _channel = MethodChannel(viewType);
  static const _driver = 'mediacodec_embed';

  final VideoController controller;
  final VideoParams params;
  final void Function(String reason) onFailure;
  NativePlayer get _player => controller.player;
  AndroidHdrConfiguration get _config =>
      controller.configuration as AndroidHdrConfiguration;

  static bool allowsDirect(String? hwdec) =>
      hwdec != null &&
      hwdec.split(',').any(const {'auto', 'auto-safe', 'mediacodec'}.contains);

  static String? mimeType(String codec) => switch (codec.toLowerCase()) {
    'hevc' || 'h265' => 'video/hevc',
    'av1' => 'video/av01',
    'vp9' => 'video/x-vnd.on2.vp9',
    _ => null,
  };

  static Future<String?> unsupportedReason(
    VideoParams params,
    String codec,
  ) async {
    final mime = mimeType(codec);
    if (mime == null ||
        (params.gamma != 'pq' && params.gamma != 'hlg') ||
        (params.rotate ?? 0) != 0 ||
        (params.w ?? 0) <= 0 ||
        (params.h ?? 0) <= 0) {
      return '当前视频格式不支持直出';
    }
    try {
      final result = await _channel.invokeMethod<String>('support', {
        'gamma': params.gamma,
        'mime': mime,
        'width': params.w,
        'height': params.h,
      });
      return switch (result) {
        'supported' => null,
        'display' => '屏幕不支持当前 HDR 格式',
        'decoder' => '没有匹配的 10 位硬件解码器',
        _ => '当前视频格式不支持直出',
      };
    } on PlatformException {
      return '无法查询设备 HDR 能力';
    } on MissingPluginException {
      return '设备未提供 HDR 接口';
    }
  }

  int? _surface;
  VoidCallback? _hideSurface;
  String? _texture;
  String? _track;
  bool _changedDecoder = false;
  Timer? _check;
  bool _closed = false;
  bool get active => _texture != null;

  void attach(int wid, {VoidCallback? hideSurface}) {
    if (_closed || _player.disposed || wid == _surface) return;
    if (wid == 0 || wid == -1) {
      onFailure('无法创建原生视频画面');
      return;
    }
    if (_surface != null) detach(_surface!);
    _surface = wid;
    _hideSurface = hideSurface;
    var attempts = 0;
    var confirmed = false;
    _check = Timer.periodic(const Duration(milliseconds: 150), (timer) {
      if (_player.disposed || _closed || _surface != wid) {
        timer.cancel();
        return;
      }
      if (!active) {
        _bind(wid);
      } else if (_player.getProperty('current-vo') == _driver &&
          _player.getProperty('vo-configured') == 'yes' &&
          _player.getProperty('wid') == wid.toString() &&
          _player.getProperty('hwdec-current') == 'mediacodec') {
        if (confirmed) timer.cancel();
        confirmed = true;
        return;
      } else {
        confirmed = false;
      }
      if (timer.tick >= 80 || (!_player.state.buffering && ++attempts >= 24)) {
        timer.cancel();
        onFailure('原生解码或显示初始化失败');
      }
    });
    _bind(wid);
  }

  void _bind(int wid) {
    // rect is empty until the plugin's async texture resize and wid update
    // have both completed. Never let those writes race the direct output.
    if (controller.rect.value?.isEmpty ?? true) return;
    final texture = _player.getProperty('wid');
    final handle = int.tryParse(texture);
    if (handle == null || handle == 0 || handle == -1) return;
    _texture = texture;
    _track = _player.getProperty('vid');
    _config._direct = true;
    // Switch the output once. A transient vo=null while decoding active video
    // forces a second decoder restart with no MediaCodec surface.
    _changedDecoder = _player.getProperty('hwdec-current') != 'mediacodec';
    if (_changedDecoder) _player.setProperty('hwdec', 'mediacodec');
    _player.setProperty('wid', wid.toString());
    // mpv's mediacodec_embed requires a valid JNI Surface reference.
    if (_player.getProperty('wid') != wid.toString()) {
      onFailure('无法绑定原生视频画面');
      return;
    }
    _player.setProperty('vo', _driver);
  }

  void detach(int wid, {bool restoreTexture = true}) {
    if (wid != _surface) return;
    _check?.cancel();
    _surface = null;
    _hideSurface = null;
    final texture = _texture;
    _texture = null;
    if (texture == null) return;
    _config._direct = false;
    if (_player.disposed) return;
    if (!restoreTexture || _player.getProperty('wid') == '0') {
      _player
        ..setProperty('vo', 'null')
        ..setProperty('wid', '0');
    } else {
      _player
        ..setProperty('wid', texture)
        ..setProperty('vo', 'gpu');
    }
    if (_changedDecoder) _player.setProperty('hwdec', _config.hwdec!);
    if (!restoreTexture) return;
    // Failed VO initialization can deselect the video track.
    if (_player.getProperty('vid') == 'no' && (_track?.isNotEmpty ?? false)) {
      _player.setProperty('vid', _track!);
    }
  }

  void close({bool restoreTexture = true}) {
    if (_closed) return;
    _closed = true;
    _hideSurface?.call();
    if (_surface case final wid?) detach(wid, restoreTexture: restoreTexture);
  }
}
