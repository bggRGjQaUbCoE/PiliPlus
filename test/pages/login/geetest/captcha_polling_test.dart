import 'dart:async';

import 'package:PiliPlus/pages/login/geetest/captcha_polling.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tick = Duration(milliseconds: 250);

  testWidgets('a slow WebView probe skips ticks and then resumes', (
    tester,
  ) async {
    final pending = Completer<void>();
    var calls = 0;
    final polling = CaptchaPolling(
      probe: (_) async {
        calls++;
        await pending.future;
      },
      fallback: () async {},
    );
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 1);
    pending.complete();
    await tester.pump();
    await tester.pump(tick);
    expect(calls, 2);
    polling.stop();
  });

  testWidgets('stop invalidates pending results and cancels delayed reload', (
    tester,
  ) async {
    final pending = Completer<void>();
    var reloads = 0;
    var results = 0;
    final polling = CaptchaPolling(
      probe: (session) async {
        await pending.future;
        if (session.active) results++;
      },
      fallback: () async {
        reloads++;
      },
    );
    await tester.pump(tick);
    polling
      ..stop()
      ..stop();
    pending.complete();
    await tester.pump(const Duration(seconds: 12));
    expect(results, 0);
    expect(reloads, 0);
  });

  testWidgets('the active session keeps its one-shot five-second fallback', (
    tester,
  ) async {
    var reloads = 0;
    final polling = CaptchaPolling(
      probe: (_) async {},
      fallback: () async {
        reloads++;
      },
    );
    await tester.pump(const Duration(milliseconds: 4999));
    expect(reloads, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(reloads, 1);
    await tester.pump(const Duration(seconds: 6));
    expect(reloads, 1);
    polling.stop();
  });
}
