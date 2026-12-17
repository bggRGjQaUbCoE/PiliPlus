import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_data_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// 假详情控制器：请求由测试通过 Completer 控制，无网络、无 UI。
class FakeDataController extends CommonDataController<String, String> {
  final List<Completer<LoadingState<String>>> requests = [];
  final List<String?> toasts = [];
  int callCount = 0;
  bool throwOnNextRequest = false;

  @override
  Future<LoadingState<String>> customGetData() {
    callCount++;
    if (throwOnNextRequest) {
      throwOnNextRequest = false;
      throw StateError('boom');
    }
    final completer = Completer<LoadingState<String>>();
    requests.add(completer);
    return completer.future;
  }

  @override
  void onRefreshErrorToast(String? errMsg, {bool keptData = true}) =>
      toasts.add(errMsg);
}

void main() {
  group('CommonDataController 失败路径', () {
    test('customGetData 抛异常 → Error 且 isLoading 复位，后续刷新可用', () async {
      final controller = FakeDataController();

      controller.throwOnNextRequest = true;
      await controller.queryData();

      expect(controller.loadingState.value, isA<Error>());
      expect(controller.isLoading, isFalse);

      final retry = controller.queryData();
      expect(controller.callCount, 2);
      controller.requests.single.complete(const Success('ok'));
      await retry;

      expect(controller.loadingState.value.data, 'ok');
      expect(controller.isLoading, isFalse);
    });

    test('有旧数据时刷新失败 → 保留 Success 并提示一次', () async {
      final controller = FakeDataController();

      final first = controller.queryData();
      controller.requests[0].complete(const Success('old'));
      await first;

      final refresh = controller.onRefresh();
      controller.requests[1].complete(const Error('网络错误'));
      await refresh;

      expect(controller.loadingState.value.data, 'old');
      expect(controller.toasts, ['网络错误']);
      expect(controller.isLoading, isFalse);
    });

    test('首刷失败（无旧数据）→ 置 Error', () async {
      final controller = FakeDataController();

      final first = controller.queryData();
      controller.requests[0].complete(const Error('boom'));
      await first;

      expect(controller.loadingState.value, isA<Error>());
      expect(controller.toasts, isEmpty);
    });

    test('isLoading 卡 true 时 onReload 仍恢复', () async {
      final controller = FakeDataController();
      controller.isLoading = true;

      final reload = controller.onReload();
      expect(controller.callCount, 1, reason: 'onReload 必须绕过守卫');

      controller.requests.single.complete(const Success('ok'));
      await reload;

      expect(controller.loadingState.value.data, 'ok');
      expect(controller.isLoading, isFalse);
    });

    test('refresh 在飞时再次 refresh → 旧响应丢弃、新响应生效', () async {
      final controller = FakeDataController();

      final stale = controller.queryData();
      final latest = controller.onRefresh();
      expect(controller.callCount, 2, reason: 'refresh 不得被在飞请求挡住');

      controller.requests[0].complete(const Success('stale'));
      await stale;
      expect(
        controller.loadingState.value,
        isA<Loading>(),
        reason: '旧代际响应必须丢弃',
      );

      controller.requests[1].complete(const Success('fresh'));
      await latest;
      expect(controller.loadingState.value.data, 'fresh');
      expect(controller.isLoading, isFalse);
    });
  });
}
