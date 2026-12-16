import 'package:flutter/widgets.dart' show BuildContext, Element;

extension BuildContextExt on BuildContext {
  void refresh() {
    if (mounted) {
      (this as Element).markNeedsBuild();
    }
  }
}
