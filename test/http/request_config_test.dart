import 'package:PiliPlus/http/init.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Request.trustAnyCertificate', () {
    test('proxy mode does not trust certificates on its own', () {
      expect(
        Request.trustAnyCertificate(
          debugMode: false,
          prefAllow: false,
        ),
        isFalse,
      );
    });

    test('Pref.badCertificateCallback governs proxy and direct mode alike', () {
      expect(
        Request.trustAnyCertificate(
          debugMode: false,
          prefAllow: true,
        ),
        isTrue,
      );
      expect(
        Request.trustAnyCertificate(
          debugMode: false,
          prefAllow: false,
        ),
        isFalse,
      );
    });

    test('debug mode keeps main.dart semantics', () {
      expect(
        Request.trustAnyCertificate(
          debugMode: true,
          prefAllow: false,
        ),
        isTrue,
      );
    });
  });
}
