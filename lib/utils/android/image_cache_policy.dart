import 'dart:async';

import 'package:flutter/widgets.dart';

/// One observer for the lifetime of the Android app.
class AndroidImageCachePolicy with WidgetsBindingObserver {
  AndroidImageCachePolicy(this._cache, int budgetMiB)
    : _foregroundBytes = budgetMiB << 20 {
    final binding = WidgetsBinding.instance..addObserver(this);
    _cache.maximumSizeBytes = _foregroundBytes;
    if (binding.lifecycleState == AppLifecycleState.paused) {
      didChangeAppLifecycleState(AppLifecycleState.paused);
    }
  }

  final ImageCache _cache;
  final int _foregroundBytes;
  Timer? _trim;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      // Avoid decoding again after a short app switch. Inactive includes PiP.
      _trim ??= Timer(const Duration(seconds: 30), () {
        _trim = null;
        _cache.maximumSizeBytes = _foregroundBytes ~/ 4;
      });
    } else if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      _trim?.cancel();
      _trim = null;
      _cache.maximumSizeBytes = _foregroundBytes;
    }
  }

  void dispose() {
    _trim?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
