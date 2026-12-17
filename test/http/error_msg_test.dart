import 'package:PiliPlus/http/error_msg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('risk-control and auth codes have readable messages', () {
    expect(errorMsg[-352], '风控校验失败，请检查登录状态');
    for (final code in [-412, -509, -601, -101, -10403]) {
      expect(errorMsg[code], isNotNull, reason: '$code');
      expect(errorMsg[code], isNotEmpty, reason: '$code');
    }
  });
}
