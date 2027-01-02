import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as path;

/// mpv reports the content peak relative to 203 cd/m². Snap down to a
/// milli-PQ code so that small metadata fluctuations reuse the same shader.
int? pqPeakCode(String? gamma, double? sigPeak) {
  if (gamma != 'pq' || sigPeak == null || !sigPeak.isFinite || sigPeak <= 0) {
    return null;
  }
  final nits = (sigPeak * 203).clamp(203, 10000);
  if (nits >= 9999) return null;
  final y = math.pow(nits / 10000, 2610 / 16384);
  final pq = math.pow(
    (3424 / 4096 + 2413 / 128 * y) / (1 + 2392 / 128 * y),
    2523 / 32,
  );
  return (pq * 1000).floor();
}

/// Parameters for a smooth shoulder in PQ signal space. Narrow the shoulder
/// on low-peak sources so even a 203 nit master preserves 100 nit midtones.
/// The linear part retains separation in highlights above the metadata peak.
({double knee, double slope, double rolloff}) pqShoulder(int peakCode) {
  final peak = peakCode / 1000;
  final width = 0.30 * (peak - 0.35);
  final knee = peak - width;
  const linearShare = 0.30;
  final slope = linearShare * width / (1 - knee);
  // Solve f(1) = peak with f'(knee) = 1.
  final rolloff = (1 - peak) / ((1 - linearShare) * width * (1 - knee));
  return (knee: knee, slope: slope, rolloff: rolloff);
}

/// MAIN runs on nonlinear RGB before libmpv clips to the signalled peak.
/// A shared scale keeps neutral pixels neutral. Never use on HLG or SDR.
String pqHeadroomShader(int peakCode) {
  final curve = pqShoulder(peakCode);
  return '''
//!HOOK MAIN
//!BIND HOOKED
//!DESC PQ highlight headroom
vec4 hook() {
    vec4 c = HOOKED_tex(HOOKED_pos);
    const float knee = ${curve.knee.toStringAsFixed(7)};
    const float slope = ${curve.slope.toStringAsFixed(7)};
    const float rolloff = ${curve.rolloff.toStringAsFixed(7)};
    float v = max(max(c.r, c.g), c.b);
    if (v > knee) {
        float t = v - knee;
        float mapped = knee + t * (slope + (1.0 - slope) / (1.0 + rolloff * t));
        c.rgb *= mapped / v;
    }
    return c;
}
''';
}

Future<String> pqShaderPath(String directory, int peakCode) async {
  final file = File(path.join(directory, 'pq_headroom_v2_$peakCode.glsl'));
  final source = pqHeadroomShader(peakCode);
  if (!file.existsSync() || await file.readAsString() != source) {
    await file.parent.create(recursive: true);
    await file.writeAsString(source, flush: true);
  }
  return file.path;
}
