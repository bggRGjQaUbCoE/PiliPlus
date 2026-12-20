import 'package:material_ui/material_ui.dart';

class ViewSafeArea extends StatelessWidget {
  const ViewSafeArea.only({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    this.left = false,
    this.top = false,
    this.right = false,
    this.bottom = false,
    this.child,
  });

  const ViewSafeArea.horizontal({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    this.top = false,
    this.bottom = false,
    this.child,
  }) : left = true,
       right = true;

  const ViewSafeArea.top({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    this.left = false,
    this.right = false,
    this.bottom = false,
    this.child,
  }) : top = true;

  const ViewSafeArea.bottom({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    this.left = false,
    this.top = false,
    this.right = false,
    this.child,
  }) : bottom = true;

  const ViewSafeArea.fab({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    this.left = false,
    this.top = false,
    this.right = true,
    this.bottom = true,
    this.child,
  });

  final bool top;
  final bool left;
  final bool right;
  final bool bottom;
  final double minTop;
  final double minLeft;
  final double minRight;
  final double minBottom;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return Padding(
      padding: .only(
        top: top ? padding.top + minTop : minTop,
        left: left ? padding.left + minLeft : minLeft,
        right: right ? padding.right + minRight : minRight,
        bottom: bottom ? padding.bottom + minBottom : minBottom,
      ),
      child: child,
    );
  }
}
