import 'package:PiliPlus/models/common/enum_with_label.dart';

enum BackgroundAudioMode implements EnumWithLabel {
  off('关闭'),
  cellular('仅移动网络'),
  always('所有网络');

  @override
  final String label;
  const BackgroundAudioMode(this.label);
}
