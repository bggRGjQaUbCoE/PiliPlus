import 'dart:async' show Timer;
import 'dart:ui' show VoidCallback;

import 'package:flutter/gestures.dart'
    show
        GestureRecognizer,
        PointerDeviceKind,
        Offset,
        GestureArenaEntry,
        PointerDownEvent,
        PointerEvent,
        PointerMoveEvent,
        PointerUpEvent,
        PointerCancelEvent,
        GestureDisposition,
        kTouchSlop,
        GestureBinding;

/// Recognizes a two-finger double-tap touch gesture without interfering with
/// single-finger taps, single-finger double-taps, or two-finger pinch/scale.
class TwoFingerDoubleTapGestureRecognizer extends GestureRecognizer {
  TwoFingerDoubleTapGestureRecognizer({
    super.debugOwner,
    super.supportedDevices = const <PointerDeviceKind>{PointerDeviceKind.touch},
    this.onTwoFingerDoubleTap,
    this.maxTapDuration = const Duration(milliseconds: 300),
    this.doubleTapTimeout = const Duration(milliseconds: 400),
    this.touchSlop = kTouchSlop,
  });

  VoidCallback? onTwoFingerDoubleTap;

  /// Maximum duration from the first finger down to the last finger up within
  /// a single two-finger tap.
  final Duration maxTapDuration;

  /// Maximum interval between the end of the first two-finger tap and the
  /// start of the second two-finger tap.
  final Duration doubleTapTimeout;

  /// Maximum movement allowed per finger before rejecting (so pinch/drag wins).
  final double touchSlop;

  final Map<int, Offset> _initialPositions = <int, Offset>{};
  final Set<int> _downPointers = <int>{};
  final Set<int> _trackedPointers = <int>{};
  final Map<int, GestureArenaEntry> _entries = <int, GestureArenaEntry>{};
  final Set<int> _heldPointers = <int>{};

  int _maxConcurrentPointers = 0;
  int _totalPointerCount = 0;
  Duration? _tapStartTimestamp;
  bool _currentTapInvalid = false;

  bool _firstTapCompleted = false;
  Timer? _doubleTapTimer;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    final pointer = event.pointer;
    if (_trackedPointers.contains(pointer)) return;

    // While a previous tap is invalidated with fingers still down, track any
    // new physical pointers until lift without joining the gesture arena.
    if (_currentTapInvalid) {
      _downPointers.add(pointer);
      _trackedPointers.add(pointer);
      GestureBinding.instance.pointerRouter.addRoute(pointer, _handleEvent);
      return;
    }

    if (_downPointers.isEmpty) {
      _tapStartTimestamp = event.timeStamp;
      _maxConcurrentPointers = 0;
      _totalPointerCount = 0;
      // Second tap started within doubleTapTimeout: cancel the inter-tap timer
      // so holding the second tap across the 400ms mark won't reset state.
      if (_firstTapCompleted) {
        _doubleTapTimer?.cancel();
        _doubleTapTimer = null;
      }
    }

    _downPointers.add(pointer);
    _trackedPointers.add(pointer);
    _initialPositions[pointer] = event.position;
    _totalPointerCount++;
    if (_downPointers.length > _maxConcurrentPointers) {
      _maxConcurrentPointers = _downPointers.length;
    }

    GestureBinding.instance.pointerRouter.addRoute(pointer, _handleEvent);
    _entries[pointer] = GestureBinding.instance.gestureArena.add(pointer, this);

    // More than two simultaneous or alternating fingers: not a two-finger tap.
    if (_maxConcurrentPointers > 2 || _totalPointerCount > 2) {
      _invalidateCurrentTap(resetDoubleTap: true);
    }
  }

  void _handleEvent(PointerEvent event) {
    final pointer = event.pointer;
    if (!_trackedPointers.contains(pointer)) return;

    if (event is PointerMoveEvent) {
      if (_currentTapInvalid) return;
      final initial = _initialPositions[pointer];
      if (initial != null &&
          (event.position - initial).distanceSquared > touchSlop * touchSlop) {
        _invalidateCurrentTap(resetDoubleTap: true);
      }
    } else if (event is PointerUpEvent) {
      _downPointers.remove(pointer);
      _stopTrackingPointer(pointer);

      if (_currentTapInvalid) {
        if (_downPointers.isEmpty) {
          _resetCurrentTapState();
        }
        return;
      }

      if (_downPointers.isNotEmpty) {
        // Hold the lifted pointer's arena until the remaining finger lifts so
        // sweep(pointer) does not prematurely award victory when no other
        // recognizer (e.g. DoubleTap in live rooms) holds the arena.
        if (_entries.containsKey(pointer) && _heldPointers.add(pointer)) {
          GestureBinding.instance.gestureArena.hold(pointer);
        }
        return;
      }

      final start = _tapStartTimestamp;
      final elapsed = start != null ? event.timeStamp - start : Duration.zero;
      final isValidTwoFingerTap =
          _maxConcurrentPointers == 2 &&
          _totalPointerCount == 2 &&
          elapsed <= maxTapDuration;

      if (isValidTwoFingerTap) {
        _resolveAll(GestureDisposition.accepted);
        _releaseHeldPointers();
        _onValidTwoFingerTap();
      } else {
        _resolveAll(GestureDisposition.rejected);
        _releaseHeldPointers();
        _resetDoubleTapState();
      }
      _resetCurrentTapState();
    } else if (event is PointerCancelEvent) {
      _downPointers.remove(pointer);
      _stopTrackingPointer(pointer);
      _invalidateCurrentTap(resetDoubleTap: true);
    }
  }

  void _onValidTwoFingerTap() {
    if (_firstTapCompleted) {
      _resetDoubleTapState();
      if (onTwoFingerDoubleTap != null) {
        invokeCallback<void>('onTwoFingerDoubleTap', onTwoFingerDoubleTap!);
      }
    } else {
      _firstTapCompleted = true;
      _doubleTapTimer?.cancel();
      _doubleTapTimer = Timer(doubleTapTimeout, _resetDoubleTapState);
    }
  }

  void _invalidateCurrentTap({required bool resetDoubleTap}) {
    _currentTapInvalid = true;
    _resolveAll(GestureDisposition.rejected);
    _releaseHeldPointers();
    if (resetDoubleTap) {
      _resetDoubleTapState();
    }
    if (_downPointers.isEmpty) {
      _resetCurrentTapState();
    }
  }

  void _resolveAll(GestureDisposition disposition) {
    if (_entries.isEmpty) return;
    final entries = List<GestureArenaEntry>.from(_entries.values);
    _entries.clear();
    for (final entry in entries) {
      entry.resolve(disposition);
    }
  }

  void _releaseHeldPointers() {
    if (_heldPointers.isEmpty) return;
    final held = List<int>.from(_heldPointers);
    _heldPointers.clear();
    for (final pointer in held) {
      GestureBinding.instance.gestureArena.release(pointer);
    }
  }

  void _stopTrackingPointer(int pointer) {
    if (_trackedPointers.remove(pointer)) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _handleEvent);
    }
    _initialPositions.remove(pointer);
  }

  void _stopTrackingAll() {
    for (final pointer in List<int>.from(_trackedPointers)) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _handleEvent);
    }
    _trackedPointers.clear();
    _initialPositions.clear();
  }

  void _resetCurrentTapState() {
    _downPointers.clear();
    _stopTrackingAll();
    _entries.clear();
    _releaseHeldPointers();
    _maxConcurrentPointers = 0;
    _totalPointerCount = 0;
    _tapStartTimestamp = null;
    _currentTapInvalid = false;
  }

  void _resetDoubleTapState() {
    _firstTapCompleted = false;
    _doubleTapTimer?.cancel();
    _doubleTapTimer = null;
  }

  @override
  void acceptGesture(int pointer) {
    _entries.remove(pointer);
    _heldPointers.remove(pointer);
  }

  @override
  void rejectGesture(int pointer) {
    final wasInArena = _entries.remove(pointer) != null;
    // Keep _heldPointers intact on self-initiated rejection so the caller's
    // _releaseHeldPointers() after _resolveAll() actually releases the hold
    // without sweeping synchronously inside _resolve/_tryToResolveArena.
    if (!wasInArena) return;

    // External rejection: this pointer's arena is being resolved externally,
    // so drop its hold record and invalidate/release any remaining entries.
    _heldPointers.remove(pointer);
    _invalidateCurrentTap(resetDoubleTap: true);
  }

  @override
  void dispose() {
    _resetDoubleTapState();
    _resolveAll(GestureDisposition.rejected);
    _releaseHeldPointers();
    _resetCurrentTapState();
    super.dispose();
  }

  @override
  String get debugDescription => 'two finger double tap';
}
