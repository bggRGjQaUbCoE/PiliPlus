import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:flutter/widgets.dart' show GlobalKey;

extension GlobalKeyExt on GlobalKey {
  void refresh([_]) => currentContext?.refresh();
}
