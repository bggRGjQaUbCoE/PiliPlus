import 'dart:math' as math;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/emote_tooltip.dart';
import 'package:PiliPlus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/image/cached_network_svg_image.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_reverse.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models/dynamics/article_content_model.dart'
    show ArticleContentModel, Rich, Style, Word, Node;
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:re_highlight/languages/all.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';

class OpusContent extends StatelessWidget {
  final List<ArticleContentModel> opus;
  final ValueGetter<List<SourceModel>> images;
  final double maxWidth;
  final String opusId;
  final bool reverse;

  const OpusContent({
    super.key,
    required this.opus,
    required this.images,
    required this.maxWidth,
    required this.opusId,
    required this.reverse,
  });

  static InlineSpan _node2Widget({
    required Node item,
    bool isQuote = false,
    required String opusId,
    required ColorScheme colorScheme,
    required ValueGetter<double> surfaceLuminance,
  }) {
    const iconSize = 17.0;
    switch (item.type) {
      case 'TEXT_NODE_TYPE_RICH' when (item.rich != null):
        final rich = item.rich!;
        switch (rich.type) {
          case 'RICH_TEXT_NODE_TYPE_EMOJI':
            Emoji emoji = rich.emoji!;
            final size = 20.0 * emoji.size;
            return WidgetSpan(
              rawText: rich.origText,
              child: emoteTooltipBuilder(
                url: emoji.url,
                triggerMode: .tap,
                emote: rich.origText,
                jumpUrl: emoji.jumpUrl,
                colorScheme: colorScheme,
                child: NetworkImgLayer(
                  width: size,
                  height: size,
                  src: emoji.url,
                  type: .emote,
                ),
              ),
            );
          default:
            InlineSpan? icon;
            final isRich = rich.type != 'RICH_TEXT_NODE_TYPE_TEXT';
            final color = isRich ? colorScheme.primary : null;
            switch (rich.type) {
              case 'RICH_TEXT_NODE_TYPE_WEB':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.link,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_AV':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_VOTE':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.bar_chart_rounded,
                    size: iconSize,
                    color: colorScheme.primary,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_LOTTERY':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.redeem_rounded,
                    size: iconSize,
                    color: colorScheme.primary,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_LIVE':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.live_tv,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_COMMENT':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    FontAwesomeIcons.comment,
                    color: color,
                    size: 16,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_GAME':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.sports_esports_outlined,
                    color: color,
                    size: 19,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_MUSIC':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    MdiIcons.musicCircleOutline,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_GOODS':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.shopping_bag_outlined,
                    color: color,
                    size: iconSize,
                  ),
                );
              case 'RICH_TEXT_NODE_TYPE_MANGA':
                icon = WidgetSpan(
                  alignment: .middle,
                  child: Icon(
                    Icons.newspaper,
                    color: color,
                    size: iconSize,
                  ),
                );
            }
            return TextSpan(
              style: _getStyle(rich.style, color: color),
              children: [
                ?icon,
                if (isRich) const TextSpan(text: ' '),
                TextSpan(
                  text: '${rich.text}',
                  recognizer: NoDeadlineTapGestureRecognizer()
                    ..onTap = () {
                      switch (rich.type) {
                        case 'RICH_TEXT_NODE_TYPE_AT':
                          Get.toNamed('/member?mid=${rich.rid}');
                        case 'RICH_TEXT_NODE_TYPE_VOTE':
                          final rid = parseIntOrNull(rich.rid);
                          if (rid != null) showVoteDialog(Get.context!, rid);
                        case 'RICH_TEXT_NODE_TYPE_LOTTERY':
                          Get.toNamed(
                            '/webview',
                            parameters: {
                              'url':
                                  'https://www.bilibili.com/h5/lottery/result?business_id=$opusId',
                            },
                          );
                        default:
                          if (rich.jumpUrl != null) {
                            PiliScheme.routePushFromUrl(rich.jumpUrl!);
                          }
                      }
                    },
                ),
              ],
            );
        }
      case 'TEXT_NODE_TYPE_FORMULA' when (item.formula != null):
        final latex = item.formula!.latexContent!;
        return WidgetSpan(
          child: CachedNetworkSVGImage(
            cacheKey: latex,
            semanticsLabel: latex,
            '${HttpString.apiBaseUrl}/x/web-frontend/mathjax/tex?formula=${Uri.encodeComponent(latex)}',
            colorFilter: ColorFilter.mode(
              colorScheme.onSurfaceVariant,
              BlendMode.srcIn,
            ),
            alignment: .centerLeft,
            placeholderBuilder: (_) => Text(latex),
            errorBuilder: (_) => Text(latex),
          ),
        );
      default:
        if (item.link case final link?) {
          return TextSpan(
            text: link.showText,
            style: _getStyle(
              link.style,
              color: colorScheme.primary,
              fontSize: link.effectiveFontSize,
            ),
            recognizer: NoDeadlineTapGestureRecognizer()
              ..onTap = () => PiliScheme.routePushFromUrl(link.link!),
          );
        }
        return _getSpan(
          item.word,
          brightness: colorScheme.brightness,
          surfaceLuminance: surfaceLuminance,
          defaultColor: isQuote ? colorScheme.onSurfaceVariant : null,
        );
    }
  }

  static TextStyle _getStyle(
    Style? style, {
    Color? color,
    double? fontSize,
  }) => TextStyle(
    decoration: style?.strikethrough == true
        ? TextDecoration.lineThrough
        : null,
    decorationColor: color,
    fontStyle: style?.italic == true ? .italic : null,
    fontWeight: style?.bold == true ? .bold : null,
    color: color,
    fontSize: style?.fontSize ?? fontSize ?? 16,
  );

  static TextSpan _getSpan(
    Word? word, {
    Color? defaultColor,
    required Brightness brightness,
    required ValueGetter<double> surfaceLuminance,
  }) {
    Color? color;
    if (word?.adaptiveColor(brightness) case final c?) {
      final tmpColor = Color(c);
      double max = tmpColor.computeLuminance();
      double min = surfaceLuminance();
      if (max < min) {
        final tmp = max;
        max = min;
        min = tmp;
      }

      // WCAG AA : (max + 0.05) / (min + 0.05) > 3.0
      if (max > 3.0 * min + 0.1) {
        color = tmpColor;
      }
    }
    return TextSpan(
      text: word?.words,
      style: _getStyle(
        word?.style,
        color: color ?? defaultColor,
        fontSize: word?.effectiveFontSize,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // if (kDebugMode) debugPrint('opusContent');
    if (opus.isEmpty) {
      return const SliverToBoxAdapter();
    }

    final colorScheme = ColorScheme.of(context);
    late final isDarkMode = colorScheme.isDark;
    double? surfaceLuminance;
    double getSurfaceLuminance() =>
        surfaceLuminance ??= colorScheme.surface.computeLuminance();

    late final highlight = Highlight()..registerLanguages(builtinAllLanguages);

    return SliverListReverse.separated(
      reverse: reverse,
      itemCount: opus.length,
      itemBuilder: (context, index) {
        final element = opus[index];
        try {
          switch (element.paraType) {
            case 1 || 4:
              final isQuote = element.paraType == 4;
              List<InlineSpan>? spans;
              if (element.text?.nodes case final nodes?) {
                spans = nodes
                    .map(
                      (item) => _node2Widget(
                        item: item,
                        opusId: opusId,
                        colorScheme: colorScheme,
                        surfaceLuminance: getSurfaceLuminance,
                      ),
                    )
                    .toList();
              } else if (element.blockquote?.children case final children?) {
                spans = [
                  for (final child in children)
                    ...?child.text?.nodes?.map(
                      (item) => _node2Widget(
                        item: item,
                        opusId: opusId,
                        colorScheme: colorScheme,
                        surfaceLuminance: getSurfaceLuminance,
                      ),
                    ),
                ];
              }
              Widget widget = Text.rich(
                textAlign: switch (element.align) {
                  1 => .center,
                  2 => .end,
                  _ => null,
                },
                TextSpan(children: spans),
              );
              if (isQuote) {
                widget = Container(
                  padding: const .only(left: 8, top: 4, right: 4, bottom: 4),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: colorScheme.outlineVariant,
                        width: 4,
                      ),
                    ),
                    borderRadius: const .all(Radius.circular(6)),
                    color: colorScheme.onInverseSurface,
                  ),
                  child: widget,
                );
              }
              return widget;
            case 2 when (element.pic != null):
              final pics = element.pic!.pics!;
              if (pics.length == 1) {
                final pic = pics.first;
                double? width = pic.width == null
                    ? null
                    : math.min(maxWidth, pic.width!);
                final height = width == null || pic.height == null
                    ? null
                    : width * pic.height! / pic.width!;
                width ??= maxWidth;
                Widget child = CachedNetworkImage(
                  width: width,
                  height: height,
                  gaplessPlayback: true,
                  memCacheWidth: width.cacheSize(context),
                  imageUrl: ImageUtils.thumbnailUrl(pic.url!, 60),
                  fadeInDuration: const Duration(milliseconds: 120),
                  fadeOutDuration: const Duration(milliseconds: 120),
                  placeholder: (_, _) => Image.asset(Assets.loading),
                );
                if (!(pic.isLongPic ?? false)) {
                  child = fromHero(
                    tag: '${pic.url!}$hashCode',
                    child: child,
                  );
                }
                final images = this.images();
                return GestureDetector(
                  onTap: () => PageUtils.imageView(
                    imgList: images,
                    initialPage: images.indexWhere((e) => e.url == pic.url),
                    quality: 60,
                    tag: hashCode.toString(),
                  ),
                  child: child,
                );
              } else {
                return ImageGridView(
                  picArr: pics
                      .map(
                        (e) => ImageModel(
                          width: e.width,
                          height: e.height,
                          url: e.url!,
                        ),
                      )
                      .toList(),
                );
              }
            case 3:
              if (element.line?.pic case final pic?) {
                final height = pic.height?.toDouble();
                return CachedNetworkImage(
                  fit: .contain,
                  height: height,
                  width: maxWidth,
                  gaplessPlayback: true,
                  memCacheWidth: maxWidth.cacheSize(context),
                  imageUrl: ImageUtils.thumbnailUrl(pic.url!),
                  placeholder: (_, _) => const SizedBox.shrink(),
                );
              } else {
                return const Divider();
              }
            case 5 when (element.list?.children?.isNotEmpty == true):
              return Text.rich(
                TextSpan(
                  children: element.list!.children!.mapIndexed((i, e) {
                    return TextSpan(
                      children: [
                        const WidgetSpan(
                          child: Icon(MdiIcons.circleMedium),
                          alignment: .middle,
                        ),
                        ...?e.children?.map((child) {
                          return TextSpan(
                            children: child.text?.nodes
                                ?.map(
                                  (item) => _node2Widget(
                                    item: item,
                                    opusId: opusId,
                                    colorScheme: colorScheme,
                                    surfaceLuminance: getSurfaceLuminance,
                                  ),
                                )
                                .toList(),
                          );
                        }),
                        if (i < element.list!.items!.length - 1)
                          const TextSpan(text: '\n'),
                      ],
                    );
                  }).toList(),
                ),
              );
            case 5 when (element.list?.items?.isNotEmpty == true):
              return Text.rich(
                TextSpan(
                  children: element.list!.items!.mapIndexed((i, e) {
                    return TextSpan(
                      children: [
                        const WidgetSpan(
                          child: Icon(MdiIcons.circleMedium),
                          alignment: .middle,
                        ),
                        ...e.nodes!.map((item) {
                          if (item.word != null) {
                            return _getSpan(
                              item.word,
                              brightness: colorScheme.brightness,
                              surfaceLuminance: getSurfaceLuminance,
                            );
                          }
                          if (item.rich case Rich(
                            :final text,
                            :final jumpUrl,
                          )) {
                            final hasUrl =
                                jumpUrl != null && jumpUrl.isNotEmpty;
                            return TextSpan(
                              text: '${hasUrl ? '\u{1F517}' : ''}$text',
                              recognizer: hasUrl
                                  ? (NoDeadlineTapGestureRecognizer()
                                      ..onTap = () =>
                                          PiliScheme.routePushFromUrl(jumpUrl))
                                  : null,
                              style: hasUrl
                                  ? TextStyle(color: colorScheme.primary)
                                  : null,
                            );
                          }
                          return const TextSpan();
                        }),
                        if (i < element.list!.items!.length - 1)
                          const TextSpan(text: '\n'),
                      ],
                    );
                  }).toList(),
                ),
              );
            case 6 when element.linkCard?.card?.type != null:
              double? height = 65;
              final card = element.linkCard!.card!;
              final type = card.type;
              Widget child;
              switch (type) {
                case 'LINK_CARD_TYPE_UGC':
                  final ugc = card.ugc!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: ugc.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                ugc.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text(
                              ugc.descSecond!,
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_ITEM_NULL':
                  height = null;
                  final itemNull = card.itemNull!;
                  child = Text.rich(
                    TextSpan(
                      children: [
                        WidgetSpan(
                          alignment: .bottom,
                          child: Icon(
                            Icons.error,
                            size: 18,
                            color: colorScheme.outline,
                          ),
                        ),
                        TextSpan(
                          text: ' ${itemNull.text}(${card.oid})',
                        ),
                      ],
                    ),
                  );
                case 'LINK_CARD_TYPE_COMMON':
                  final common = card.common!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: common.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                common.title!,
                                maxLines: 1,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (common.desc1 != null)
                              Text(
                                common.desc1!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                            if (common.desc2 != null)
                              Text(
                                common.desc2!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_LIVE':
                  final live = card.live!;
                  final liveState = live.liveState == 1;
                  child = Row(
                    spacing: 10,
                    children: [
                      Stack(
                        clipBehavior: .none,
                        children: [
                          NetworkImgLayer(
                            width: 104,
                            height: 65,
                            src: live.cover,
                            borderRadius: const .all(.circular(6)),
                          ),
                          PBadge(
                            top: 6,
                            right: 6,
                            text: liveState ? '直播中' : '直播结束',
                            type: liveState ? .primary : .gray,
                          ),
                        ],
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                live.title!,
                                maxLines: 1,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (live.descFirst != null)
                              Text(
                                live.descFirst!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                            if (live.descSecond != null)
                              Text(
                                live.descSecond!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_OPUS':
                  final opus = card.opus!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: opus.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                opus.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text(
                              '${opus.authorName} · ${opus.statView ?? 0}阅读',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_VOTE':
                  final vote = card.vote!;
                  child = Row(
                    spacing: 10,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: const .all(.circular(6)),
                          color: colorScheme.secondaryContainer,
                        ),
                        width: 70,
                        height: 50,
                        alignment: .center,
                        child: Icon(
                          Icons.bar_chart_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                vote.desc!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text(
                              '${vote.joinNum}人参与',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_MUSIC':
                  final music = card.music!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 104,
                        height: 65,
                        src: music.cover,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                music.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (music.label != null)
                              Text(
                                music.label!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case 'LINK_CARD_TYPE_GOODS':
                  height = null;
                  final goods = card.goods!;
                  child = Column(
                    children: goods.items!.map((e) {
                      Widget child = SizedBox(
                        height: 65,
                        child: Row(
                          spacing: 10,
                          children: [
                            NetworkImgLayer(
                              width: 104,
                              height: 65,
                              src: e.cover,
                              borderRadius: const .all(.circular(6)),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: .start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      e.name!,
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                    ),
                                  ),
                                  if (e.brief?.isNotEmpty == true)
                                    Text(
                                      e.brief!,
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colorScheme.outline,
                                      ),
                                    ),
                                  if (e.price?.isNotEmpty == true)
                                    Text(
                                      '${e.price!}起',
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colorScheme.outline,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                      if (e.jumpUrl?.isNotEmpty ?? false) {
                        return GestureDetector(
                          onTap: () => PiliScheme.routePushFromUrl(e.jumpUrl!),
                          child: child,
                        );
                      }
                      return child;
                    }).toList(),
                  );
                case "LINK_CARD_TYPE_EVA3_VIDEO":
                  final info = card.eva3Video!.info!;
                  Widget cover = NetworkImgLayer(
                    width: 104,
                    height: 65,
                    src: info.cover,
                    borderRadius: const .all(.circular(6)),
                  );
                  if (info.videoTs?.durationText != null) {
                    cover = Stack(
                      clipBehavior: .none,
                      children: [
                        cover,
                        PBadge(
                          right: 4,
                          bottom: 4,
                          type: .gray,
                          text: info.videoTs?.durationText,
                        ),
                      ],
                    );
                  }
                  child = Row(
                    spacing: 10,
                    children: [
                      cover,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                info.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            if (info.statInfos case final statInfos?
                                when statInfos.isNotEmpty)
                              Text(
                                statInfos.map((e) => e.text).join('    '),
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_OPUS":
                  final info = card.eva3Opus!.info!;
                  final cover = info.pics?.firstOrNull?.src;
                  child = Row(
                    spacing: 10,
                    children: [
                      if (cover != null && cover.isNotEmpty)
                        NetworkImgLayer(
                          width: 104,
                          height: 65,
                          src: cover,
                          borderRadius: const .all(.circular(6)),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                info.title!,
                                maxLines: 2,
                                overflow: .ellipsis,
                              ),
                            ),
                            // if (info.content?.isNotEmpty ?? false)
                            //   Text(
                            //     info.content!,
                            //     maxLines: 1,
                            //     overflow: .ellipsis,
                            //     style: TextStyle(
                            //       fontSize: 13,
                            //       color: colorScheme.outline,
                            //     ),
                            //   ),
                            Text.rich(
                              TextSpan(
                                children:
                                    [
                                          if (info.badge != null)
                                            TextSpan(text: info.badge),
                                          if (info.authorName != null)
                                            TextSpan(
                                              text: 'UP: ${info.authorName!}',
                                            ),
                                          if (info.view != null)
                                            TextSpan(text: info.view!),
                                          if (info.reply != null)
                                            TextSpan(text: info.reply!),
                                        ]
                                        .expand((e) sync* {
                                          yield const TextSpan(text: ' ');
                                          yield e;
                                        })
                                        .skip(1)
                                        .toList(),
                              ),
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_USER":
                  height = null;
                  final info = card.eva3User!.info!;
                  final user = info.user!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 48,
                        height: 48,
                        type: .avatar,
                        src: user.face,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Text(
                              user.name!,
                              maxLines: 1,
                              overflow: .ellipsis,
                            ),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: info.follower),
                                  const TextSpan(text: '   '),
                                  TextSpan(text: info.like),
                                ],
                              ),
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                            if (info.desc != null)
                              Text(
                                info.desc!,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.outline,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_TOY":
                  final info = card.eva3Toy!.info!;
                  final user = info.up!;
                  child = Row(
                    spacing: 10,
                    children: [
                      NetworkImgLayer(
                        width: 65,
                        height: 65,
                        src: info.poster,
                        borderRadius: const .all(.circular(6)),
                      ),
                      Expanded(
                        child: Column(
                          spacing: 2,
                          crossAxisAlignment: .start,
                          children: [
                            Expanded(
                              child: Text(
                                info.title!,
                                maxLines: 1,
                                overflow: .ellipsis,
                              ),
                            ),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: user.name),
                                  const TextSpan(text: '   '),
                                  TextSpan(text: info.statText),
                                ],
                              ),
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_VOTE":
                  height = null;
                  final info = card.eva3Vote!.info!;
                  child = Row(
                    spacing: 10,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: colorScheme.surface,
                          borderRadius: const .all(.circular(8)),
                        ),
                        width: 60,
                        height: 42,
                        child: Icon(
                          Icons.bar_chart_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: .start,
                          children: [
                            Text(
                              info.title!,
                              maxLines: 1,
                              overflow: .ellipsis,
                            ),
                            Text(
                              '${NumUtils.numFormat(info.joinNum)}人参与',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                case "LINK_CARD_TYPE_EVA3_COMMENT":
                  height = null;
                  final comment = card.eva3Comment!.info!;
                  child = Text(
                    '${comment.linkShowText}:\n${comment.source!.desc}',
                  );
                default:
                  throw UnimplementedError(
                    '\nparaType: ${element.paraType},\ncard type: $type',
                  );
              }
              child = Padding(
                padding: const .all(8),
                child: SizedBox(height: height, child: child),
              );
              if (!(type == 'LINK_CARD_TYPE_ITEM_NULL' ||
                  type == 'LINK_CARD_TYPE_GOODS')) {
                child = InkWell(
                  onTap: () {
                    try {
                      switch (type) {
                        case 'LINK_CARD_TYPE_VOTE':
                          showVoteDialog(
                            context,
                            card.vote?.voteId ?? int.parse(card.oid!),
                          );
                          return;
                        case 'LINK_CARD_TYPE_EVA3_USER':
                          Get.toNamed(
                            '/member?mid=${card.eva3User!.info!.user!.mid}',
                          );
                          return;
                        case 'LINK_CARD_TYPE_EVA3_VOTE':
                          final id = card.eva3Vote!.info!.voteId!;
                          showVoteDialog(context, .parse(id));
                          return;
                      }

                      final url = switch (type) {
                        'LINK_CARD_TYPE_UGC' => card.ugc!.jumpUrl,
                        'LINK_CARD_TYPE_COMMON' => card.common!.jumpUrl,
                        'LINK_CARD_TYPE_LIVE' => card.live!.jumpUrl,
                        'LINK_CARD_TYPE_OPUS' => card.opus!.jumpUrl,
                        'LINK_CARD_TYPE_MUSIC' => card.music!.jumpUrl,
                        'LINK_CARD_TYPE_EVA3_VIDEO' =>
                          card.eva3Video!.info!.jumpUrl,
                        'LINK_CARD_TYPE_EVA3_OPUS' =>
                          card.eva3Opus!.info!.jumpUrl,
                        'LINK_CARD_TYPE_EVA3_TOY' =>
                          card.eva3Toy!.info!.jumpUri,
                        'LINK_CARD_TYPE_EVA3_COMMENT' =>
                          card.eva3Comment!.resourceUrl!,
                        _ => null,
                      };
                      if (url != null && url.isNotEmpty) {
                        PiliScheme.routePushFromUrl(url);
                      }
                    } catch (_) {}
                  },
                  borderRadius: const .all(.circular(8)),
                  child: child,
                );
              }
              return Material(
                color: colorScheme.onInverseSurface,
                borderRadius: const .all(.circular(8)),
                child: child,
              );
            case 7 when (element.code != null):
              final renderer = TextSpanRenderer(
                null,
                isDarkMode ? githubDarkTheme : githubTheme,
              );
              highlight
                  .highlightAuto(
                    element.code!.content!,
                    element.code!.lang == 'language-clike'
                        ? const ['c', 'java']
                        : [
                            element.code!.lang!
                                .replaceAll('language-', '')
                                .replaceAll('like', ''),
                          ],
                  )
                  .render(renderer);
              return Container(
                padding: const .all(12),
                decoration: BoxDecoration(
                  borderRadius: const .all(.circular(8)),
                  color: colorScheme.onInverseSurface,
                ),
                width: .infinity,
                child: Text.rich(renderer.span!),
              );
            case 8 when (element.heading?.nodes?.isNotEmpty == true):
              return Text.rich(
                TextSpan(
                  children: element.heading!.nodes!
                      .map(
                        (e) => _node2Widget(
                          item: e,
                          opusId: opusId,
                          colorScheme: colorScheme,
                          surfaceLuminance: getSurfaceLuminance,
                        ),
                      )
                      .toList(),
                ),
              );
            default:
              if (kDebugMode) debugPrint('unknown type ${element.paraType}');
              if (element.text?.nodes?.isNotEmpty == true) {
                return Text.rich(
                  textAlign: element.align == 1 ? .center : null,
                  TextSpan(
                    children: element.text!.nodes!
                        .map<TextSpan>(
                          (item) => _getSpan(
                            item.word,
                            brightness: colorScheme.brightness,
                            surfaceLuminance: getSurfaceLuminance,
                          ),
                        )
                        .toList(),
                  ),
                );
              }

              return Text(
                '不支持的类型 (${element.paraType})',
                style: const TextStyle(
                  fontWeight: .bold,
                  color: Colors.red,
                ),
              );
          }
        } catch (e, s) {
          return Text(
            '错误的类型 $e${kDebugMode ? '\n$s' : ''}',
            style: const TextStyle(
              fontWeight: .bold,
              color: Colors.red,
            ),
          );
        }
      },
      separatorBuilder: (context, index) => const SizedBox(height: 10),
    );
  }
}

Widget moduleBlockedItem(
  BuildContext context,
  ColorScheme colorScheme,
  ModuleBlocked moduleBlocked,
) {
  late final isDarkMode = colorScheme.isDark;

  BoxDecoration? bgImg(double width) {
    return moduleBlocked.bgImg == null
        ? null
        : BoxDecoration(
            borderRadius: const .all(.circular(6)),
            border: .all(
              width: 0.8,
              color: isDarkMode
                  ? colorScheme.surfaceContainerHighest
                  : colorScheme.surfaceContainerHigh,
            ),
            image: DecorationImage(
              fit: .fill,
              image: ResizeImage(
                CachedNetworkImageProvider(
                  ImageUtils.thumbnailUrl(
                    isDarkMode
                        ? moduleBlocked.bgImg!.imgDark
                        : moduleBlocked.bgImg!.imgDay,
                  ),
                ),
                width: width.cacheSize(context),
              ),
            ),
          );
  }

  Widget icon(double width) {
    return CachedNetworkImage(
      width: width,
      memCacheWidth: width.cacheSize(context),
      fit: .contain,
      gaplessPlayback: true,
      imageUrl: ImageUtils.thumbnailUrl(
        isDarkMode ? moduleBlocked.icon!.imgDark : moduleBlocked.icon!.imgDay,
      ),
      placeholder: (_, _) => const SizedBox.shrink(),
    );
  }

  Widget btn(
    BuildContext context, {
    OutlinedBorder? shape,
    VisualDensity? visualDensity,
    EdgeInsetsGeometry? padding,
  }) {
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        tapTargetSize: .shrinkWrap,
        visualDensity: visualDensity,
        shape: shape,
        padding: padding,
        foregroundColor: Colors.white,
        backgroundColor: colorScheme.btnColor,
      ),
      onPressed: () {
        if (moduleBlocked.button!.jumpUrl?.isNotEmpty == true) {
          PiliScheme.routePushFromUrl(moduleBlocked.button!.jumpUrl!);
        }
      },
      child: Row(
        mainAxisSize: .min,
        children: [
          if (moduleBlocked.button!.icon?.isNotEmpty == true)
            CachedNetworkImage(
              height: 16,
              color: Colors.white,
              gaplessPlayback: true,
              memCacheHeight: 16.cacheSize(context),
              placeholder: (_, _) => const SizedBox.shrink(),
              imageUrl: ImageUtils.safeThumbnailUrl(moduleBlocked.button!.icon),
            ),
          Text(moduleBlocked.button!.text ?? ''),
        ],
      ),
    );
  }

  if (moduleBlocked.blockedType == 1) {
    return Align(
      alignment: .centerLeft,
      child: LayoutBuilder(
        builder: (context, constraints) {
          var maxWidth = constraints.maxWidth;
          maxWidth = maxWidth <= 255 ? maxWidth : math.min(400, maxWidth * 0.8);
          return Container(
            width: maxWidth,
            height: maxWidth,
            decoration: bgImg(maxWidth),
            padding: const .all(12),
            child: Column(
              mainAxisAlignment: .center,
              children: [
                if (moduleBlocked.icon != null)
                  icon(math.max(40, maxWidth / 7)),
                if (moduleBlocked.hintMessage?.isNotEmpty == true) ...[
                  const SizedBox(height: 5),
                  Text(
                    moduleBlocked.hintMessage!,
                    textAlign: .center,
                    style: TextStyle(color: colorScheme.outline),
                  ),
                ],
                if (moduleBlocked.button != null) ...[
                  const SizedBox(height: 8),
                  btn(
                    context,
                    visualDensity: const VisualDensity(vertical: -2.5),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
  return LayoutBuilder(
    builder: (context, constraints) {
      return Container(
        decoration: bgImg(constraints.maxWidth),
        padding: const .all(12),
        child: Row(
          spacing: 8,
          children: [
            if (moduleBlocked.icon != null) icon(42),
            Expanded(
              child: Column(
                spacing: 2,
                mainAxisSize: .min,
                crossAxisAlignment: .start,
                children: [
                  if (moduleBlocked.title?.isNotEmpty == true)
                    Text(moduleBlocked.title!),
                  if (moduleBlocked.hintMessage?.isNotEmpty == true)
                    Text(
                      moduleBlocked.hintMessage!,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.outline,
                      ),
                    ),
                ],
              ),
            ),
            if (moduleBlocked.button != null)
              btn(
                context,
                visualDensity: const VisualDensity(
                  vertical: -3,
                  horizontal: -4,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: .all(.circular(6)),
                ),
                padding: const .symmetric(horizontal: 10),
              ),
          ],
        ),
      );
    },
  );
}

Widget opusCollection(ColorScheme colorScheme, ModuleCollection item) {
  return Padding(
    padding: const .only(bottom: 10),
    child: Material(
      borderRadius: const .all(.circular(8)),
      color: colorScheme.onInverseSurface,
      child: InkWell(
        borderRadius: const .all(.circular(8)),
        onTap: () => Get.toNamed(
          '/articleList',
          parameters: {'id': '${item.id}'},
        ),
        child: Padding(
          padding: const .all(10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .start,
                  children: [
                    Text(item.title!),
                    Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            alignment: .middle,
                            child: Icon(
                              size: 18,
                              Icons.article_outlined,
                              color: colorScheme.outline,
                            ),
                          ),
                          TextSpan(
                            text: '${item.name} · ${item.count}',
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.keyboard_arrow_right,
                color: colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
