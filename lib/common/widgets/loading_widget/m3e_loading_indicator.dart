import 'package:material_ui/material_ui.dart';

class M3ELoadingIndicator extends StatelessWidget {
  const M3ELoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return LoadingIndicator(
      polygons: _indeterminatePolygons,
      color: ColorScheme.of(context).secondaryFixedDim,
      constraints: const BoxConstraints(minWidth: 60.0, minHeight: 60.0),
    );
  }
}

final List<RoundedPolygon> _indeterminatePolygons =
    List<RoundedPolygon>.unmodifiable(<RoundedPolygon>[
      MaterialShapes.cookie9Sided,
      MaterialShapes.pentagon,
      MaterialShapes.pill,
      MaterialShapes.sunny,
      MaterialShapes.cookie4Sided,
      MaterialShapes.oval,
      MaterialShapes.softBurst,
    ]);
