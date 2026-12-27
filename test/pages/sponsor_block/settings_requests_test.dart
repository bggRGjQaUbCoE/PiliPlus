import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:PiliPlus/pages/sponsor_block/settings_requests.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const first = Success(
    UserInfo(viewCount: 1, minutesSaved: 2, segmentCount: 3),
  );
  const second = Success(
    UserInfo(viewCount: 4, minutesSaved: 5, segmentCount: 6),
  );

  test(
    'identity change clears visible statistics and ignores older refresh',
    () async {
      final requests = SponsorSettingsRequests();
      await requests.loadUser(() async => first);
      final slow = Completer<LoadingState<UserInfo>>();
      final old = requests.loadUser(() => slow.future);
      final next = requests.loadUser(() async => second);
      expect(requests.userInfo.value, isA<Loading>());
      await next;
      slow.complete(first);
      await old;
      expect(requests.userInfo.value, second);
    },
  );

  test(
    'server change resets both fields and stale failures cannot overwrite them',
    () async {
      final requests = SponsorSettingsRequests();
      await requests.checkServer(() async => const Error('old'));
      await requests.loadUser(() async => first);
      final ready = Completer<LoadingState<void>>();
      final stats = Completer<LoadingState<UserInfo>>();
      final old = Future.wait([
        requests.checkServer(() => ready.future),
        requests.loadUser(() => stats.future),
      ]);
      expect(requests.serverStatus.value, isNull);
      expect(requests.userInfo.value, isA<Loading>());
      await requests.loadUser(() async => second);
      await requests.checkServer(() async => const Success(null));
      ready.complete(const Error('stale'));
      stats.completeError(StateError('stale'));
      await old;
      expect(requests.serverStatus.value, isTrue);
      expect(requests.userInfo.value, second);
    },
  );

  test('disposed page ignores late readiness and statistics', () async {
    final requests = SponsorSettingsRequests();
    final old = Future.wait([
      requests.checkServer(() async => const Success(null)),
      requests.loadUser(() async => first),
    ]);
    requests.dispose();
    await old;
    expect(requests.serverStatus.value, isNull);
    expect(requests.userInfo.value, isA<Loading>());
  });
}
