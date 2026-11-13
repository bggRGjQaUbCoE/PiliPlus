import 'package:PiliPlus/common/widgets/text_ellipsis/paragraph_ellipsis.dart';
import 'package:material_ui/material_ui.dart';

class RichTextEllipsis extends RichText {
  RichTextEllipsis({
    super.key,
    required super.text,
    super.textAlign,
    super.textDirection,
    super.softWrap,
    super.overflow,
    super.textScaleFactor,
    super.textScaler,
    super.maxLines,
    super.locale,
    super.strutStyle,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.hyphens,
    super.selectionRegistrar,
    super.selectionColor,
  });

  @override
  RenderParagraphEllipsis createRenderObject(BuildContext context) {
    return RenderParagraphEllipsis(
      text,
      textAlign: textAlign,
      textDirection: textDirection ?? Directionality.of(context),
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      strutStyle: strutStyle,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      hyphens: hyphens,
      locale: locale ?? Localizations.maybeLocaleOf(context),
      registrar: selectionRegistrar,
      selectionColor: selectionColor,
    );
  }
}
