import 'package:material_ui/material_ui.dart';

class ViewSliverSafeArea extends StatelessWidget {
  const ViewSliverSafeArea.only({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    this.left = false,
    this.right = false,
    this.bottom = false,
    this.sliver,
  });

  const ViewSliverSafeArea.all({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 100,
    this.sliver,
  }) : left = true,
       right = true,
       bottom = true;

  const ViewSliverSafeArea.bottom({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 100,
    this.left = false,
    this.right = false,
    this.sliver,
  }) : bottom = true;

  const ViewSliverSafeArea.horizontal({
    super.key,
    this.minTop = 0,
    this.minLeft = 0,
    this.minRight = 0,
    this.minBottom = 0,
    this.bottom = false,
    this.sliver,
  }) : left = true,
       right = true;

  final bool left;
  final bool right;
  final bool bottom;
  final double minTop;
  final double minLeft;
  final double minRight;
  final double minBottom;
  final Widget? sliver;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SliverPadding(
      padding: .only(
        top: minTop,
        left: left ? padding.left + minLeft : minLeft,
        right: right ? padding.right + minRight : minRight,
        bottom: bottom ? padding.bottom + minBottom : minBottom,
      ),
      sliver: sliver,
    );
  }
}
