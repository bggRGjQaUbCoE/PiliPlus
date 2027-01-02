import 'package:PiliPlus/utils/android/video_refresh.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('manual preference, PiP and disabled mode block requests', () {
    expect(
      VideoRefresh.allowed(enabled: true, preference: 'manual', pip: false),
      isFalse,
    );
    expect(
      VideoRefresh.allowed(enabled: true, preference: null, pip: true),
      isFalse,
    );
    expect(
      VideoRefresh.allowed(enabled: false, preference: null, pip: false),
      isFalse,
    );
    expect(
      VideoRefresh.allowed(enabled: true, preference: null, pip: false),
      isTrue,
    );
  });
  DisplayMode mode(int rate, {int w = 1080}) => DisplayMode(
    id: rate,
    width: w,
    height: 2400,
    refreshRate: rate.toDouble(),
  );
  test(
    'video cadence stays on the same resolution and avoids needless switches',
    () {
      final modes = [mode(60), mode(120), mode(48, w: 720), mode(96)];
      expect(matchRefreshRate(23.976, mode(60), modes), 96);
      expect(matchRefreshRate(25, mode(60), modes), isNull);
      expect(matchRefreshRate(30, mode(60), modes), isNull);
      expect(matchRefreshRate(24, mode(120), modes), isNull);
      expect(matchRefreshRate(double.nan, mode(60), modes), isNull);
      expect(matchRefreshRate(24, mode(120), modes, requested: 120), 120);
      expect(matchRefreshRate(48, mode(120), modes, requested: 120), 96);
      expect(matchRefreshRate(25, mode(120), modes, requested: 120), isNull);
      expect(matchRefreshRate(24, mode(0), modes), isNull);
    },
  );
}
