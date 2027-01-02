import 'package:PiliPlus/utils/ios/vertical_bar_edge.dart';
import 'package:material_ui/material_ui.dart';

class DuoStatusBackdrop extends StatelessWidget {
  const DuoStatusBackdrop({super.key, required this.layout});

  final IOSVerticalBarLayout layout;

  @override
  Widget build(BuildContext context) {
    final surface = ColorScheme.of(context).surface;
    final isRight = layout.edge == .right;
    return LayoutBuilder(
      builder: (context, constraints) {
        final occlusion = layout.occlusionIn(constraints.biggest);
        if (occlusion.isEmpty) return const SizedBox.shrink();
        return Stack(
          children: [
            Positioned.fromRect(
              rect: occlusion,
              child: AbsorbPointer(
                child: ShaderMask(
                  blendMode: .dstIn,
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.transparent],
                    stops: [0.87, 1],
                  ).createShader(rect),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: isRight
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        end: isRight
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        colors: [surface, surface.withValues(alpha: 0)],
                        stops: const [0.78, 1],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
