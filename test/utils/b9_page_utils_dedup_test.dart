import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 路由去重（Batch9 F3-07）。
///
/// 口径：`toDupNamed`/`toLiveRoom` 默认去重——同路由名、同 query、同 arguments
/// 的二次 push（双击卡片、深链重复投递）只留先来的那一个；**同路由不同
/// arguments 必须照旧能叠**（`/videoV` 靠 arguments 区分是哪个视频）。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `toDupNamed` 删掉 `if (!off && _isDuplicatePush(...)) return null;`：
///   第 1 组红（双击推了两次）；
/// - `isSameRouteTarget` 去掉 arguments 比较（只比路由名，等于用 GetX 的
///   `preventDuplicates`）：第 2 组红（A 视频 → B 视频被误拦）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('isSameRouteTarget 判据（F3-07）', () {
    test('路由名 + arguments 全等才算同一目标', () {
      expect(
        PageUtils.isSameRouteTarget(
          '/videoV',
          arguments: const {'cid': 1},
          currentRoute: '/videoV',
          currentArguments: const {'cid': 1},
        ),
        isTrue,
      );
      expect(
        PageUtils.isSameRouteTarget(
          '/videoV',
          arguments: const {'cid': 2},
          currentRoute: '/videoV',
          currentArguments: const {'cid': 1},
        ),
        isFalse,
        reason: '同路由不同视频必须能叠（旧 preventDuplicates 的误杀点）',
      );
      expect(
        PageUtils.isSameRouteTarget(
          '/videoV',
          arguments: const {'cid': 1},
          currentRoute: '/home',
          currentArguments: const {'cid': 1},
        ),
        isFalse,
      );
    });

    test('arguments 都是 null（/member?mid= 这类）也算同一目标', () {
      expect(
        PageUtils.isSameRouteTarget(
          '/member?mid=1',
          currentRoute: '/member?mid=1',
          currentArguments: null,
        ),
        isTrue,
      );
      expect(
        PageUtils.isSameRouteTarget(
          '/member?mid=2',
          currentRoute: '/member?mid=1',
          currentArguments: null,
        ),
        isFalse,
      );
    });

    test('query parameters 参与比较', () {
      expect(
        PageUtils.isSameRouteTarget(
          '/webview',
          parameters: const {'url': 'https://a'},
          currentRoute: '/webview?url=https%3A%2F%2Fa',
          currentArguments: null,
        ),
        isTrue,
      );
      expect(
        PageUtils.isSameRouteTarget(
          '/webview',
          parameters: const {'url': 'https://b'},
          currentRoute: '/webview?url=https%3A%2F%2Fa',
          currentArguments: null,
        ),
        isFalse,
      );
    });

    test('arguments 里含不可比较对象时按「不重复」处理，不抛', () {
      expect(
        PageUtils.isSameRouteTarget(
          '/videoV',
          arguments: {'x': _BoomEquals()},
          currentRoute: '/videoV',
          currentArguments: {'x': _BoomEquals()},
        ),
        isFalse,
      );
    });
  });

  group('toDupNamed / toLiveRoom 去重接线（F3-07）', () {
    testWidgets('同路由同 arguments 双推只留一个，不同 arguments 照旧能叠', (tester) async {
      final observer = _PushObserver();
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: '/',
          getPages: [
            GetPage(name: '/', page: () => const Text('home')),
            GetPage(name: '/videoV', page: () => const Text('video')),
            GetPage(name: '/liveRoom', page: () => const Text('live')),
          ],
          navigatorObservers: [observer],
        ),
      );
      await tester.pumpAndSettle();
      observer.pushes.clear();

      PageUtils.toDupNamed('/videoV', arguments: {'cid': 1});
      await tester.pumpAndSettle();
      expect(observer.pushes, ['/videoV']);

      // 双击/重复投递：同一个目标，只留先来的那个。
      PageUtils.toDupNamed('/videoV', arguments: {'cid': 1});
      await tester.pumpAndSettle();
      expect(observer.pushes, ['/videoV']);

      // 点另一个视频：同路由不同 arguments，必须照旧叠一个。
      PageUtils.toDupNamed('/videoV', arguments: {'cid': 2});
      await tester.pumpAndSettle();
      expect(observer.pushes, ['/videoV', '/videoV']);
    });

    testWidgets('toLiveRoom 同房间不叠，换房间照常进', (tester) async {
      final observer = _PushObserver();
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: '/',
          getPages: [
            GetPage(name: '/', page: () => const Text('home')),
            GetPage(name: '/liveRoom', page: () => const Text('live')),
          ],
          navigatorObservers: [observer],
        ),
      );
      await tester.pumpAndSettle();
      observer.pushes.clear();

      PageUtils.toLiveRoom(1);
      await tester.pumpAndSettle();
      expect(observer.pushes, ['/liveRoom']);
      expect(Get.arguments, 1);

      PageUtils.toLiveRoom(1);
      await tester.pumpAndSettle();
      expect(observer.pushes, ['/liveRoom'], reason: '同房间重复进不叠页');

      PageUtils.toLiveRoom(2);
      await tester.pumpAndSettle();
      expect(observer.pushes, ['/liveRoom', '/liveRoom']);
      expect(Get.arguments, 2);
    });
  });
}

class _PushObserver extends NavigatorObserver {
  final List<String> pushes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes.add(route.settings.name ?? '');
    super.didPush(route, previousRoute);
  }
}

class _BoomEquals {
  @override
  bool operator ==(Object other) => throw StateError('boom');

  @override
  int get hashCode => 0;
}
