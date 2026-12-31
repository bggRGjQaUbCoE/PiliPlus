import 'dart:io';

import 'package:PiliPlus/plugin/pl_player/utils/hdr_mapping.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  test('PQ peak follows the decoded luminance metadata', () {
    expect(pqPeakCode('pq', 1), 580);
    expect(pqPeakCode('pq', 4.926108360290527), 751);
    expect(pqPeakCode('pq', 4000 / 203), 902);
    expect(pqPeakCode('pq', 10000 / 203), isNull);
  });

  test('never applies PQ mapping to HLG, SDR or unknown peaks', () {
    for (final gamma in ['hlg', 'bt.1886', 'srgb', null]) {
      expect(pqPeakCode(gamma, 4.926108), isNull);
    }
    for (final invalid in [0.0, -1.0, double.infinity, double.nan, null]) {
      expect(pqPeakCode('pq', invalid), isNull);
    }
  });

  test('keeps midtones and separates whites beyond the signalled peak', () {
    for (final code in [580, 751, 902, 999]) {
      final curve = pqShoulder(code);
      double map(double v) {
        if (v <= curve.knee) return v;
        final t = v - curve.knee;
        return curve.knee +
            t * (curve.slope + (1 - curve.slope) / (1 + curve.rolloff * t));
      }

      expect(map(0.508078), 0.508078); // 100 nits
      if (code >= 751) expect(map(0.580689), 0.580689); // 203 nits
      expect(map(1), closeTo(code / 1000, 1e-9));
      expect(
        map(0.751827) - map(0.621863),
        greaterThan(code >= 751 ? 0.02 : 0.01),
      ); // 1000 vs 300
      expect(map(1) - map(0.751827), greaterThan(0.01));
      for (var i = 1; i <= 1023; ++i) {
        final v = i / 1023;
        expect(map(v), greaterThan(map((i - 1) / 1023)));
        expect(map(v), lessThanOrEqualTo(v));
      }
    }
  });

  test(
    'pre-mapping and output shaders resolve in separate directories',
    () async {
      final temp = Directory.systemTemp.createTempSync('pili hdr ');
      addTearDown(() => temp.deleteSync(recursive: true));
      final file = await pqShaderPath(temp.path, 751);
      final body = File(file).readAsStringSync();
      expect(body, contains('//!HOOK MAIN'));
      expect(body, contains('const float knee = 0.6307000;'));
      expect(body, contains('const float rolloff = '));
      final dir = path.join(temp.path, 'assets');
      final shaders = PathUtils.buildShadersAbsolutePath(dir, [
        file,
        'post.glsl',
      ]);
      expect(shaders.split(Platform.isWindows ? ';' : ':'), [
        file,
        path.join(dir, 'post.glsl'),
      ]);
    },
  );
}
