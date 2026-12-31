import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:material_ui/material_ui.dart';

/// Keep both controls mounted while the paused player collapses to the
/// "continue playing" toolbar. Each bar needs its natural height for layout.
class PlayerControlBars extends StatelessWidget {
  const PlayerControlBars({required this.top, required this.bottom, super.key});

  final Widget top;
  final Widget bottom;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: CustomMultiChildLayout(
        delegate: _ControlBarsLayout(),
        children: [
          LayoutId(id: Alignment.topCenter, child: top),
          LayoutId(id: Alignment.bottomCenter, child: bottom),
        ],
      ),
    );
  }
}

class _ControlBarsLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final constraints = BoxConstraints.tightFor(width: size.width);
    final top = layoutChild(Alignment.topCenter, constraints);
    final bottom = layoutChild(Alignment.bottomCenter, constraints);
    final fits = top.height + bottom.height <= size.height;
    positionChild(Alignment.topCenter, Offset(0, fits ? 0 : -top.height));
    positionChild(
      Alignment.bottomCenter,
      Offset(0, fits ? size.height - bottom.height : size.height),
    );
  }

  @override
  bool shouldRelayout(_ControlBarsLayout oldDelegate) => false;
}

class AppBarAni extends StatelessWidget {
  const AppBarAni({
    super.key,
    required this.child,
    required this.toolbarAnimCtr,
    required this.isTop,
    required this.isFullScreen,
    required this.removeSafeArea,
  });

  final Widget child;
  final AnimationController toolbarAnimCtr;
  final bool isTop;
  final bool isFullScreen;
  final bool removeSafeArea;

  static final _topPos = Tween<Offset>(
    begin: const Offset(0.0, -1.0),
    end: Offset.zero,
  );

  static const _topDecoration = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: <Color>[
      Colors.transparent,
      Color(0xBF000000),
    ],
    tileMode: TileMode.mirror,
  );

  static final _bottomPos = Tween<Offset>(
    begin: const Offset(0, 1.2),
    end: Offset.zero,
  );

  static const _bottomDecoration = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Colors.transparent,
      Color(0xBF000000),
    ],
    tileMode: TileMode.mirror,
  );

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: toolbarAnimCtr.drive(isTop ? _topPos : _bottomPos),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: isTop ? _topDecoration : _bottomDecoration,
        ),
        child: removeSafeArea
            ? child
            : ViewSafeArea.only(
                left: isFullScreen,
                right: isFullScreen,
                child: child,
              ),
      ),
    );
  }
}
