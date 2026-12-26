import 'package:PiliPlus/utils/msg_badge_clean_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MsgBadgeCleanState', () {
    test('shows unread count before the message center is opened', () {
      final state = MsgBadgeCleanState(accountMid: 1);

      expect(state.resolve(1, 23), 23);
      expect(state.cleaned, isFalse);
    });

    test('hides old unread after clean and shows again on new unread', () {
      final state = MsgBadgeCleanState(accountMid: 1)
        ..resolve(1, 23)
        ..markCleaned(1);

      expect(state.resolve(1, 23), 0);
      expect(state.resolve(1, 25), 25);
      expect(state.cleaned, isFalse);
      expect(state.resolve(1, 25), 25);
    });

    test('tracks reads while cleaned so the next new message reappears', () {
      final state = MsgBadgeCleanState(accountMid: 1)..markCleaned(1);

      expect(state.resolve(1, 23), 0);
      expect(state.resolve(1, 5), 0);
      expect(state.resolve(1, 6), 6);
    });

    test('switching account resets the cleaned state', () {
      final state = MsgBadgeCleanState(accountMid: 1, cleaned: true);

      expect(state.resolve(2, 4), 4);
      expect(state.cleaned, isFalse);
      expect(state.accountMid, 2);
    });
  });
}
