import 'package:material_ui/material_ui.dart'
    show
        ButtonStyle,
        Color,
        WidgetState,
        WidgetStateProperty,
        WidgetStatePropertyAll,
        VisualDensity;

WidgetStateProperty<Color> overlayColor(Color foregroundColor) {
  final pressedColor = foregroundColor.withValues(alpha: 0.1);
  return WidgetStateProperty<Color>.fromMap(<WidgetState, Color>{
    .pressed: pressedColor,
    .hovered: foregroundColor.withValues(alpha: 0.08),
    .focused: pressedColor,
  });
}

ButtonStyle overlayStyle(
  Color foregroundColor, {
  VisualDensity? visualDensity,
}) {
  return ButtonStyle(
    visualDensity: visualDensity,
    overlayColor: overlayColor(foregroundColor),
    foregroundColor: WidgetStatePropertyAll(foregroundColor),
  );
}
