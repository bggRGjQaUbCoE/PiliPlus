import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

typedef _Code = ({String authCode, String url});

class _Login extends LoginPageController {
  final requests = <Completer<LoadingState<_Code>>>[];
  final polls = <Completer<Map<String, dynamic>>>[];
  int saves = 0;

  @override
  Future<LoadingState<_Code>> fetchQrCode() {
    final request = Completer<LoadingState<_Code>>();
    requests.add(request);
    return request.future;
  }

  @override
  Future<dynamic> pollQrCode(String authCode) {
    final request = Completer<Map<String, dynamic>>();
    polls.add(request);
    return request.future;
  }

  @override
  Future<void> setAccount(Map tokenInfo, List cookieInfo) async {
    saves++;
  }
}

void main() {
  const code = Success((authCode: 'fixture', url: 'https://example.invalid'));
  const accepted = {
    'status': true,
    'data': {
      'cookie_info': {'cookies': <String>[]},
    },
  };
  const tick = Duration(seconds: 1);

  testWidgets('QR tab coalesces loads, late code cannot restart after exit', (
    tester,
  ) async {
    final login = Get.put(_Login());
    login.tabController.index = 2;
    await login.refreshQRCode();
    expect(login.requests, hasLength(1));
    Get.delete<_Login>();
    login.requests.single.complete(code);
    await tester.pump(tick);
    expect(login.qrCodeTimer, isNull);
    expect(login.polls, isEmpty);
  });

  testWidgets('QR refresh drops old success and poll errors allow retries', (
    tester,
  ) async {
    final login = Get.put(_Login());
    login.tabController.index = 2;
    login.requests.single.complete(code);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(login.polls, hasLength(1));
    final refreshing = login.refreshQRCode();
    login.requests.last.complete(code);
    await refreshing;
    expect(login.qrCodeLeftTime.value, 180);
    await tester.pump(tick);
    expect(login.polls, hasLength(2));
    login.polls.first.complete(accepted);
    login.polls.last.completeError(Exception('offline'));
    await tester.pump();
    expect(login.saves, 0);
    await tester.pump(tick);
    expect(login.polls, hasLength(3));
    login.tabController.index = 0;
    login.polls.last.complete(accepted);
    await tester.pump(tick);
    expect(login.saves, 0);
    expect(login.polls, hasLength(3));
    Get.delete<_Login>();
  });

  testWidgets('QR failure is retryable and disposal ignores in-flight poll', (
    tester,
  ) async {
    final login = Get.put(_Login());
    login.tabController.index = 2;
    login.requests.single.completeError(Exception('offline'));
    await tester.pump();
    expect(login.codeInfo.value.isSuccess, isFalse);
    expect(login.codeInfo.value.dataOrNull, isNull);
    final retry = login.refreshQRCode();
    login.requests.last.complete(code);
    await retry;
    await tester.pump(tick);
    Get.delete<_Login>();
    login.polls.single.complete(accepted);
    await tester.pump(tick);
    expect(login.saves, 0);
  });
}
