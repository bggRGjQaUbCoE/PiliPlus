import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show HapticFeedback;

bool? _enableFeedback;
bool get enableFeedback => _enableFeedback ??= Pref.feedBackEnable;
set enableFeedback(bool value) => _enableFeedback = value;

void _haptic(Future<void> Function() action) {
  if (enableFeedback) {
    action();
  }
}

void feedBack() => lightImpact();
void lightImpact() => _haptic(HapticFeedback.lightImpact);
void mediumImpact() => _haptic(HapticFeedback.mediumImpact);
void heavyImpact() => _haptic(HapticFeedback.heavyImpact);
void vibrate() => _haptic(HapticFeedback.vibrate);
void selectionClick() => _haptic(HapticFeedback.selectionClick);
