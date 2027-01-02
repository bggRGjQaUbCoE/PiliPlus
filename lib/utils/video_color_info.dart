String videoColorInfo(
  String Function(String) read, {
  String? androidFallback,
}) {
  String describe(String key) {
    final gamma = read('$key/gamma');
    final primaries = read('$key/primaries');
    final transfer = switch (gamma.toLowerCase()) {
      'pq' || 'smpte2084' => 'HDR (PQ)',
      'hlg' || 'arib-std-b67' => 'HDR (HLG)',
      'srgb' ||
      'bt.1886' ||
      'bt.709' ||
      'gamma2.2' ||
      'gamma2.4' => 'SDR ($gamma)',
      '' || 'auto' || 'unknown' => '未报告传递函数',
      _ => gamma,
    };
    return primaries.isEmpty ? transfer : '$transfer · $primaries';
  }

  final mapping = read('tone-mapping');
  final param = read('tone-mapping-param');
  final curve = mapping == 'reinhard' ? '$mapping ($param)' : mapping;
  final peak = double.tryParse(read('video-params/sig-peak'));
  final target = double.tryParse(read('video-target-params/max-luma'));
  final output = read('current-vo');
  final direct =
      output == 'mediacodec_embed' && read('hwdec-current') == 'mediacodec';
  final details = [
    if (peak != null && peak.isFinite && peak > 0)
      '片源标记峰值：约 ${(peak * 203).round()} 尼特',
    if (target != null && target.isFinite && target > 0)
      '渲染目标峰值：约 ${target.round()} 尼特',
    if (output.isNotEmpty) '输出驱动：$output',
    if (direct)
      'Android 原生直出：MediaCodec → SurfaceView'
    else if (androidFallback != null)
      'Android 纹理播放：$androidFallback',
    if (!direct && read('glsl-shaders').contains('pq_headroom_v2_'))
      'PQ 高光保护已配置',
  ];
  return '片源：${describe('video-params')}\n'
      '渲染目标：${describe('video-target-params')}\n'
      '${details.isEmpty ? '' : '${details.join('\n')}\n'}'
      '${direct || curve.isEmpty ? '' : '色调映射设置：$curve\n'}'
      '渲染目标不代表屏幕实际输出';
}
