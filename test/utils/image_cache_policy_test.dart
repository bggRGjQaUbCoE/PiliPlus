import 'package:PiliPlus/utils/android/image_cache_policy.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('deferred trim is cancelled on a quick return', (tester) async {
    final cache = ImageCache();
    final policy = AndroidImageCachePolicy(cache, 64);
    addTearDown(policy.dispose);
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 10));
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump(const Duration(minutes: 1));
    expect(cache.maximumSizeBytes, 64 << 20);
  });

  testWidgets('trim after 30 seconds paused and restore on return', (
    tester,
  ) async {
    final cache = ImageCache();
    final policy = AndroidImageCachePolicy(cache, 64);
    addTearDown(policy.dispose);
    expect(cache.maximumSizeBytes, 64 << 20);
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 29));
    expect(cache.maximumSizeBytes, 64 << 20);
    await tester.pump(const Duration(seconds: 1));
    expect(cache.maximumSizeBytes, 16 << 20);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(cache.maximumSizeBytes, 64 << 20);
  });

  testWidgets('quick return and visible inactive windows keep their budget', (
    tester,
  ) async {
    final cache = ImageCache();
    final policy = AndroidImageCachePolicy(cache, 24);
    addTearDown(policy.dispose);
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 5));
    policy.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 1));
    expect(cache.maximumSizeBytes, 24 << 20);
  });
}
