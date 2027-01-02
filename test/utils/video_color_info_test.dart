import 'package:PiliPlus/utils/video_color_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('direct Android output does not claim to run texture shaders', () {
    final info = videoColorInfo(
      (key) =>
          const {
            'current-vo': 'mediacodec_embed',
            'hwdec-current': 'mediacodec',
            'video-params/gamma': 'pq',
            'glsl-shaders': 'pq_headroom_v2_751.glsl',
            'tone-mapping': 'bt.2390',
          }[key] ??
          '',
    );
    expect(info, contains('MediaCodec → SurfaceView'));
    expect(info, isNot(contains('PQ 高光保护')));
    expect(info, isNot(contains('色调映射设置')));
  });

  test('MediaCodec on the Flutter texture is not labelled direct HDR', () {
    final info = videoColorInfo(
      (key) => key == 'hwdec-current' ? 'mediacodec' : 'gpu',
      androidFallback: '屏幕不支持当前 HDR 格式',
    );
    expect(info, contains('Android 纹理播放：屏幕不支持当前 HDR 格式'));
    expect(info, isNot(contains('原生直出')));
  });

  test('reports PQ window, signalled peak and shader separately', () {
    final info = videoColorInfo(
      (key) => switch (key) {
        'current-vo' => 'gpu-next',
        'video-params/gamma' || 'video-target-params/gamma' => 'pq',
        'video-params/sig-peak' => '4.926108',
        'video-target-params/primaries' => 'bt.2020',
        'video-target-params/max-luma' => '1400.000000',
        _ => '',
      },
    );
    expect(info, contains('渲染目标：HDR (PQ) · bt.2020'));
    expect(info, contains('片源标记峰值：约 1000 尼特'));
    expect(info, contains('渲染目标峰值：约 1400 尼特'));
    expect(info, contains('输出驱动：gpu-next'));
    expect(info, isNot(contains('PQ 高光保护')));
  });

  test('the shader list reports configuration, not display capability', () {
    final info = videoColorInfo(
      (key) => switch (key) {
        'glsl-shaders' => '/hdr/pq_headroom_v2_751.glsl:/hdr/post.glsl',
        'video-target-params/max-luma' => 'NaN',
        _ => '',
      },
    );
    expect(info, contains('PQ 高光保护已配置'));
    expect(info, isNot(contains('渲染目标峰值')));
  });

  test('mapping configuration does not imply an SDR output', () {
    final info = videoColorInfo(
      (key) => switch (key) {
        'tone-mapping' => 'reinhard',
        'tone-mapping-param' => '0.400000',
        'video-params/gamma' => 'pq',
        _ => '',
      },
    );
    expect(info, contains('色调映射设置：reinhard (0.400000)'));
    expect(info, contains('渲染目标：未报告传递函数'));
    expect(info, isNot(contains('SDR')));
  });

  test('distinguishes HDR input from SDR rendering', () {
    final info = videoColorInfo(
      (key) =>
          const {
            'video-params/gamma': 'pq',
            'video-params/primaries': 'bt.2020',
            'video-target-params/gamma': 'srgb',
          }[key] ??
          '',
    );
    expect(info, contains('片源：HDR (PQ) · bt.2020'));
    expect(info, contains('渲染目标：SDR (srgb)'));
  });

  test('does not infer SDR from a missing output property', () {
    final info = videoColorInfo(
      (key) => key == 'video-params/gamma' ? 'hlg' : '',
    );
    expect(info, contains('片源：HDR (HLG)'));
    expect(info, contains('渲染目标：未报告传递函数'));
  });

  test('wide gamut alone does not imply HDR', () {
    final info = videoColorInfo(
      (key) => key.endsWith('/primaries') ? 'bt.2020' : '',
    );
    expect(info, isNot(contains('HDR')));
  });
}
