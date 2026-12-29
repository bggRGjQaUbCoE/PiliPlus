import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:material_ui/material_ui.dart';

final _heightRegex = RegExp(r'max-height:(\d+)px');

Widget htmlRender({
  required BuildContext context,
  dom.Element? element,
  String? html,
  int? imgCount,
  List<String>? imgList,
}) {
  // if (kDebugMode) debugPrint('htmlRender');
  final extensions = [
    TagExtension(
      tagsToExtend: <String>{'img'},
      builder: (ExtensionContext extensionContext) {
        try {
          final Map<String, dynamic> attributes = extensionContext.attributes;
          final List<dynamic> key = attributes.keys.toList();
          String imgUrl = key.contains('src')
              ? attributes['src'] as String
              : attributes['data-src'] as String;
          imgUrl = imgUrl.contains('@') ? imgUrl.split('@').first : imgUrl;
          final bool isEmote = imgUrl.contains('/emote/');
          final bool isMall = imgUrl.contains('/mall/');
          if (isMall) {
            return const SizedBox.shrink();
          }

          String? clazz = attributes['class'];
          String? height = _heightRegex
              .firstMatch('${attributes['style']}')
              ?.group(1);
          if (clazz?.contains('cut-off') == true || height != null) {
            return CachedNetworkImage(
              gaplessPlayback: true,
              height: height != null ? double.parse(height) : null,
              imageUrl: ImageUtils.thumbnailUrl(imgUrl),
              fit: .contain,
            );
          }
          if (isEmote) {
            const size = 22.0;
            return CachedNetworkImage(
              width: size,
              height: size,
              gaplessPlayback: true,
              imageUrl: ImageUtils.thumbnailUrl(imgUrl, quality: 60),
              fadeInDuration: const Duration(milliseconds: 120),
              fadeOutDuration: const Duration(milliseconds: 120),
              placeholder: (context, url) => Image.asset(Assets.loading),
            );
          }
          return GestureDetector(
            onTap: () => PageUtils.imageView(
              imgList: [SourceModel(url: imgUrl)],
              quality: 60,
            ),
            child: fromHero(
              tag: imgUrl,
              child: CachedNetworkImage(
                gaplessPlayback: true,
                imageUrl: ImageUtils.thumbnailUrl(imgUrl, quality: 60),
                fadeInDuration: const Duration(milliseconds: 120),
                fadeOutDuration: const Duration(milliseconds: 120),
                placeholder: (context, url) => Image.asset(Assets.loading),
              ),
            ),
          );
        } catch (err) {
          if (kDebugMode) debugPrint('错误的HTML: $element');
          return const SizedBox.shrink();
        }
      },
    ),
  ];
  final theme = Theme.of(context);
  final style = {
    'html': Style(
      fontSize: FontSize(16),
      lineHeight: .percent(160),
      letterSpacing: 0.3,
    ),
    'body': Style(margin: .zero, padding: .zero),
    'a': Style(
      color: theme.colorScheme.primary,
      textDecoration: .none,
    ),
    'br': Style(
      lineHeight: .percent(-1),
    ),
    'p': Style(
      margin: .only(bottom: 4),
    ),
    'span': Style(
      fontSize: .large,
      height: Height(1.8),
    ),
    'div': Style(height: .auto()),
    'li > p': Style(
      display: .inline,
    ),
    'li': Style(
      padding: .only(bottom: 4),
      textAlign: .justify,
    ),
    'img': Style(margin: .only(top: 4, bottom: 4)),
    'h1,h2': Style(
      fontSize: .xLarge,
      fontWeight: theme.bold,
      margin: .only(bottom: 8),
    ),
    'h3,h4,h5': Style(
      fontSize: FontSize(16),
      fontWeight: theme.bold,
      margin: .only(bottom: 4),
    ),
    'figcaption': Style(
      fontSize: .large,
      textAlign: .center,
    ),
    'strong': Style(fontWeight: theme.bold),
    'figure': Style(
      margin: .zero,
    ),
  };
  return element != null
      ? Html.fromElement(
          documentElement: element,
          extensions: extensions,
          style: style,
        )
      : Html(
          data: html,
          extensions: extensions,
          style: style,
        );
}
