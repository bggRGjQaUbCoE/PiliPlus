import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show HapticFeedback;

bool enableFeedback = Pref.feedBackEnable;
void feedBack() {
  if (enableFeedback) {
    HapticFeedback.lightImpact();
  }
}

/// Run [feedback] only when in-app haptic feedback is enabled.
void hapticFeedback(Future<void> Function() feedback) {
  if (enableFeedback) {
    feedback();
  }
}
