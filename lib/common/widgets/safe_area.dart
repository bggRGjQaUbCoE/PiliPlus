import 'package:material_ui/material_ui.dart';

class BottomSafeArea extends StatelessWidget {
  const BottomSafeArea({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    required this.child,
  });

  final double minTop;
  final double minLeft;
  final double minRight;
  final double minBottom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Padding(
      padding: .only(
        left: minLeft,
        top: minTop,
        right: minRight,
        bottom: padding.bottom + minBottom,
      ),
      child: child,
    );
  }
}
