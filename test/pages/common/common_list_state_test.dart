import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// 假分页控制器：每次请求挂起一个 Completer，由测试决定何时/如何响应，
/// 借此复现"在飞请求交错"的时序，全程无网络、无 UI。
class FakeListController extends CommonListController<String, String> {
  final List<Completer<LoadingState<String>>> requests = [];

  /// 每次 customGetData 被调用时看到的 page，用来断言请求真正发出。
  final List<int> requestedPages = [];

  final List<String?> toasts = [];

  /// 为 true 时让 customGetData 直接抛异常（模拟 html/风控页导致的解析崩溃）。
  bool throwOnNextRequest = false;

  @override
  Future<LoadingState<String>> customGetData() {
    requestedPages.add(page);
    if (throwOnNextRequest) {
      throwOnNextRequest = false;
      throw StateError('boom');
    }
    final completer = Completer<LoadingState<String>>();
    requests.add(completer);
    return completer.future;
  }

  @override
  List<String>? getDataList(String response) => [response];

  @override
  bool get endIfNullOrEmpty => false;

  @override
  void onRefreshErrorToast(String? errMsg, {bool keptData = true}) =>
      toasts.add(errMsg);
}

/// 子类自己接管页哨兵的形态：override onRefresh 后直接 queryData（page=0 表示首屏/换个 freshIdx）。
class SentinelListController extends FakeListController {
  @override
  Future<void> onRefresh() {
    page = 0;
    return queryData();
  }
}

/// 重写 handleError 并声称"已自行处理"的形态（rcmd 保留上次推荐、member 降级为 Success(null)）。
class HandledListController extends FakeListController {
  int handleErrorCalls = 0;

  @override
  bool handleError(String? errMsg) {
    handleErrorCalls++;
    return true;
  }
}

void main() {
  group('CommonListController 失败路径', () {
    test('customGetData 抛异常 → Error 且 isLoading 复位，后续刷新可用', () async {
      final controller = FakeListController();

      controller.throwOnNextRequest = true;
      await controller.queryData();

      expect(controller.loadingState.value, isA<Error>());
      expect(controller.isLoading, isFalse);
      expect(controller.toasts, isEmpty);

      // 异常之后仍能再次刷新（未被 isLoading 卡死）
      final retry = controller.queryData();
      expect(
        controller.requestedPages,
        [1, 1],
        reason: '重试必须真的发出请求（第二次调用 customGetData）',
      );
      controller.requests.single.complete(const Success('ok'));
      await retry;

      expect(controller.loadingState.value.data, ['ok']);
      expect(controller.isLoading, isFalse);
    });

    test('loadMore 在飞时 refresh → 旧响应丢弃、page 复位为 1、列表不重复', () async {
      final controller = FakeListController();

      final first = controller.queryData();
      expect(controller.requestedPages, [1]);
      controller.requests[0].complete(const Success('p1'));
      await first;
      expect(controller.loadingState.value.data, ['p1']);
      expect(controller.page, 2, reason: '成功后 page 指向下一页');

      final more = controller.onLoadMore();
      expect(controller.requestedPages, [1, 2]);

      // refresh 不被在飞的 loadMore 丢弃；page/isEnd 在请求真正发出时复位
      final refresh = controller.onRefresh();
      expect(controller.requestedPages, [1, 2, 1], reason: 'refresh 必须真的发出');
      expect(controller.page, 1);

      // 旧的 loadMore 响应晚到 → 按代际丢弃，不得 page++ 也不得追加
      controller.requests[1].complete(const Success('p2'));
      await more;
      expect(controller.loadingState.value.data, ['p1'], reason: '旧响应不得改写列表');
      expect(controller.page, 1, reason: '旧响应不得推进 page');

      controller.requests[2].complete(const Success('r1'));
      await refresh;
      expect(controller.loadingState.value.data, ['r1']);
      expect(controller.page, 2);
      expect(controller.isLoading, isFalse);
    });

    test('有旧数据时刷新失败 → 保留 Success 并提示一次', () async {
      final controller = FakeListController();

      final first = controller.queryData();
      controller.requests[0].complete(const Success('p1'));
      await first;

      final refresh = controller.onRefresh();
      controller.requests[1].complete(const Error('网络错误'));
      await refresh;

      expect(controller.loadingState.value, isA<Success<List<String>?>>());
      expect(controller.loadingState.value.data, ['p1']);
      expect(controller.toasts, ['网络错误']);
      expect(controller.isLoading, isFalse);
    });

    test('首刷失败（无旧数据）→ 置 Error', () async {
      final controller = FakeListController();

      final first = controller.queryData();
      controller.requests[0].complete(const Error('boom'));
      await first;

      expect(controller.loadingState.value, isA<Error>());
      expect(controller.toasts, isEmpty);
      expect(controller.isLoading, isFalse);
    });

    test('isLoading 卡 true 时 onReload 仍恢复', () async {
      final controller = FakeListController();
      controller.isLoading = true; // 模拟异常导致的卡死

      final reload = controller.onReload();
      expect(controller.requestedPages, [1], reason: 'onReload 必须绕过守卫');

      controller.requests.single.complete(const Success('ok'));
      await reload;

      expect(controller.loadingState.value.data, ['ok']);
      expect(controller.isLoading, isFalse);
    });

    test('forceRetry 丢弃在飞响应，只接受最新一次', () async {
      final controller = FakeListController();

      final inFlight = controller.queryData();
      final retry = controller.forceRetry();
      expect(controller.requestedPages, [1, 1]);

      controller.requests[0].complete(const Success('stale'));
      await inFlight;
      expect(controller.loadingState.value, isA<Loading>(), reason: '旧响应必须丢弃');

      controller.requests[1].complete(const Success('fresh'));
      await retry;
      expect(controller.loadingState.value.data, ['fresh']);
      expect(controller.isLoading, isFalse);
    });
  });

  group('CommonListController 页哨兵（子类 override onRefresh）', () {
    test('子类 onRefresh 把 page 置 0 → customGetData 看到 page==0', () async {
      final controller = SentinelListController();

      final refresh = controller.onRefresh();
      expect(
        controller.requestedPages,
        [0],
        reason: '基类不得把子类的 page=0 首屏哨兵改写成 1',
      );

      controller.requests.single.complete(const Success('fresh'));
      await refresh;
      expect(controller.loadingState.value.data, ['fresh']);
      expect(controller.page, 1, reason: '成功后按原语义 page++');
    });

    test('直接调 queryData()（onInit 路径，page 已是 0）不得被重置为 1', () async {
      final controller = FakeListController()..page = 0;

      final request = controller.queryData();
      expect(controller.requestedPages, [0]);
      expect(controller.page, 0);

      controller.requests.single.complete(const Success('first'));
      await request;
      expect(controller.loadingState.value.data, ['first']);
      expect(controller.page, 1);
    });

    test('首刷失败（无旧数据）仍先调 handleError；返回 true 则不置 Error', () async {
      final controller = HandledListController();

      final first = controller.queryData();
      controller.requests.single.complete(const Error('boom'));
      await first;

      expect(controller.handleErrorCalls, 1, reason: '子类勾子必须保留（member 的 tab/用户名副作用）');
      expect(controller.loadingState.value, isA<Loading>(), reason: '状态由子类决定');
      expect(controller.toasts, ['boom']);
      expect(controller.isLoading, isFalse);
    });

    test('有旧数据时 handleError 返回 true → 保留数据并提示', () async {
      final controller = HandledListController();

      final first = controller.queryData();
      controller.requests[0].complete(const Success('p1'));
      await first;

      final refresh = controller.onRefresh();
      controller.requests[1].complete(const Error('网络错误'));
      await refresh;

      expect(controller.handleErrorCalls, 1);
      expect(controller.loadingState.value.data, ['p1']);
      expect(controller.toasts, ['网络错误']);
    });
  });
}
