import 'package:flutter/widgets.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:get/get_navigation/src/routes/default_route.dart'
    show GetPageRoute;

final routeObserver = RouteObserver<GetPageRoute>();

/// 最近一次 [subscribeRouteAware] 是否因「路由不是 `GetPageRoute`」跳过订阅。
/// 诊断/单测用标记：跳过是可观测状态，而不是静默失败。
bool lastSubscribeSkipped = false;

/// 仅在路由确实为 `GetPageRoute` 时订阅 [routeObserver]，否则跳过并返回 false。
///
/// `Get.routing.route` 可空，也可能是 GetX 之外压栈的路由（如 `MaterialPageRoute`）。
/// 旧实现直接 `as GetPageRoute` 强转，在那两种情况下会在 `initState` 抛
/// `TypeError` ⇒ 整页白屏。跳过订阅只丢 `didPushNext/didPopNext` 回调，不会崩。
bool subscribeRouteAware(RouteAware subscriber, Route<dynamic>? route) {
  final target = route is GetPageRoute ? route : null;
  lastSubscribeSkipped = target == null;
  if (target == null) return false;
  routeObserver.subscribe(subscriber, target);
  return true;
}

mixin RouteAwareMixin<T extends StatefulWidget> on State<T>, RouteAware {
  @override
  void initState() {
    super.initState();
    subscribeRouteAware(this, Get.routing.route);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }
}
