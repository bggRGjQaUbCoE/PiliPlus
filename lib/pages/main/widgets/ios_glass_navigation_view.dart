import 'dart:async';

import 'package:flutter/foundation.dart' show Factory, listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderProxyBox;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef DuoNavigationItem = ({
  String id,
  String label,
  String symbol,
  String? badge,
  bool selected,
});

class IOSGlassNavigationView extends StatefulWidget {
  const IOSGlassNavigationView({
    super.key,
    required this.items,
    required this.onTap,
    this.hidden = false,
  });

  static const viewType = 'com.example.piliplus/glass_tab_bar';

  final List<DuoNavigationItem> items;
  final ValueChanged<String> onTap;
  final bool hidden;

  @override
  State<IOSGlassNavigationView> createState() => _IOSGlassNavigationViewState();
}

class _IOSGlassNavigationViewState extends State<IOSGlassNavigationView> {
  MethodChannel? _channel;
  Rect _touchRegion = Rect.zero;

  Map<String, Object> get _configuration => {
    'dark': Theme.brightnessOf(context) == .dark,
    'hidden': widget.hidden,
    'items': [
      for (final item in widget.items)
        {
          'id': item.id,
          'label': item.label,
          'symbol': item.symbol,
          'badge': item.badge,
          'selected': item.selected,
        },
    ],
  };

  void _onPlatformViewCreated(int id) {
    if (!mounted) return;
    final channel = MethodChannel('${IOSGlassNavigationView.viewType}/$id');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      switch (call) {
        case MethodCall(method: 'tap', arguments: final String id):
          widget.onTap(id);
        case MethodCall(method: 'touchRegion', :final arguments):
          _setTouchRegion(arguments);
        default:
          throw PlatformException(
            code: 'NAVIGATION_EVENT',
            message: 'Unexpected system tab event: $call',
          );
      }
    });
    unawaited(_update());
  }

  void _setTouchRegion(Object? value) {
    if (value case [
      final num left,
      final num top,
      final num right,
      final num bottom,
    ]) {
      final rect = Rect.fromLTRB(
        left.toDouble(),
        top.toDouble(),
        right.toDouble(),
        bottom.toDouble(),
      );
      if (_touchRegion != rect) setState(() => _touchRegion = rect);
    } else {
      throw FormatException('Invalid system tab touch region: $value');
    }
  }

  Future<void> _update() async {
    if (_channel case final channel?) {
      final region = await channel.invokeMethod<Object>(
        'update',
        _configuration,
      );
      if (mounted) _setTouchRegion(region);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_update());
  }

  @override
  void didUpdateWidget(IOSGlassNavigationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.items, oldWidget.items) ||
        widget.hidden != oldWidget.hidden) {
      unawaited(_update());
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _TabHitRegion(
    region: widget.hidden ? Rect.zero : _touchRegion,
    child: UiKitView(
      viewType: IOSGlassNavigationView.viewType,
      onPlatformViewCreated: _onPlatformViewCreated,
      creationParams: _configuration,
      creationParamsCodec: const StandardMessageCodec(),
      gestureRecognizers: const {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    ),
  );
}

class _TabHitRegion extends SingleChildRenderObjectWidget {
  const _TabHitRegion({required this.region, required super.child});

  final Rect region;

  @override
  _RenderTabHitRegion createRenderObject(BuildContext context) =>
      _RenderTabHitRegion(region);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderTabHitRegion renderObject,
  ) {
    renderObject.region = region;
  }
}

class _RenderTabHitRegion extends RenderProxyBox {
  _RenderTabHitRegion(this.region);

  Rect region;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    // The full-window UIKit view should intercept only the system tab bar.
    return !size.isEmpty &&
        region.contains(
          Offset(position.dx / size.width, position.dy / size.height),
        ) &&
        super.hitTest(result, position: position);
  }
}
