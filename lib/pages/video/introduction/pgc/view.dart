import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_constrained_cross_axis.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/stat.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_tag/data.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/episode.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/season.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/section.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

typedef ShowIntroDetail = Function(
  PgcInfoModel videoDetail,
  List<VideoTagItem>? videoTags,
);

class PgcIntroPage extends StatefulWidget {
  final String heroTag;
  final ShowEpisodes showEpisodes;
  final ShowIntroDetail showIntroDetail;
  final bool isPortrait;

  const PgcIntroPage({
    super.key,
    required this.heroTag,
    required this.showEpisodes,
    required this.showIntroDetail,
    required this.isPortrait,
  });

  @override
  State<PgcIntroPage> createState() => _PgcIntroPageState();
}

class _PgcIntroPageState extends State<PgcIntroPage> {
  late final PgcIntroController introController;
  late final VideoDetailController videoDetailCtr;
  late ColorScheme colorScheme;

  @override
  void initState() {
    super.initState();
    introController = Get.putOrFind(
      PgcIntroController.new,
      tag: widget.heroTag,
    );
    videoDetailCtr = introController.videoDetailCtr;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    final item = introController.pgcItem;
    final isPortrait = widget.isPortrait;
    Widget sliver = SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              _buildCover(item),
              Expanded(child: _buildInfoPanel(isPortrait, item)),
            ],
          ),
          const SizedBox(height: 6),
          // 点赞收藏转发 布局样式2
          if (introController.isPgc) actionGrid(item.stat!, introController),
          if (isPortrait ||
              !videoDetailCtr.plPlayerController.horizontalSeasonPanel) ...[
            // seasons
            if (item.hasSeasons)
              Padding(
                padding: const .only(top: 5),
                child: SeasonPanel(
                  pgcController: introController,
                  onSeasonChanged: () {
                    if (mounted) setState(() {});
                  },
                ),
              ),
            // 番剧分集
            if (item.hasEpisodes)
              EpisodePanel(
                pgcController: introController,
                showEpisodes: widget.showEpisodes,
                onChangeEpisode: introController.onChangeEpisode,
              ),
          ],
          if (item.hasSections)
            SectionPanel(
              pgcController: introController,
              showEpisodes: widget.showEpisodes,
              onChangeEpisode: introController.onChangeEpisode,
            ),
        ],
      ),
    );
    if (!introController.isPgc) {
      final brief = _buildBrief(item);
      if (brief != null) {
        sliver = SliverMainAxisGroup(slivers: [sliver, brief]);
      }
    }
    return SliverPadding(
      padding: const .fromLTRB(
        Style.safeSpace,
        Style.safeSpace,
        Style.safeSpace,
        Style.safeSpace + 50,
      ),
      sliver: sliver,
    );
  }

  Widget? _buildBrief(PgcInfoModel item) {
    final img = item.brief?.img;
    if (img != null && img.isNotEmpty) {
      return SliverPadding(
        padding: const .only(top: 10),
        sliver: CenteredSliverConstrainedCrossAxis(
          maxExtent: 400,
          sliver: SliverList.builder(
            itemCount: img.length,
            itemBuilder: (context, index) {
              final item = img[index];
              return GestureDetector(
                onTap: () => PageUtils.imageView(
                  initialPage: index,
                  imgList: img.map((e) => SourceModel(url: e.url!)).toList(),
                ),
                child: AspectRatio(
                  aspectRatio: 1 / item.aspectRatio,
                  child: NetworkImgLayer.adaptive(
                    type: .emote,
                    src: item.url,
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
    return null;
  }

  Widget _buildCover(PgcInfoModel item) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: () => PageUtils.imageView(
            imgList: [SourceModel(url: item.cover!)],
          ),
          child: fromHero(
            tag: item.cover!,
            child: NetworkImgLayer(
              width: 115,
              height: 153,
              src: item.cover!,
            ),
          ),
        ),
        if (item.rating != null)
          PBadge(
            text: '评分 ${item.rating!.score!}',
            top: null,
            right: 6,
            bottom: 6,
            left: null,
          ),
        if (!introController.isPgc)
          Positioned(
            right: 6,
            bottom: 6,
            child: Obx(() {
              final isFav = introController.isFav.value;
              return iconButton(
                size: 28,
                iconSize: 26,
                tooltip: '${isFav ? '取消' : ''}收藏',
                onPressed: () => introController.onFavPugv(isFav),
                icon: isFav
                    ? const Icon(Icons.star_rounded)
                    : const Icon(Icons.star_border_rounded),
                bgColor: isFav
                    ? colorScheme.secondaryContainer
                    : colorScheme.onInverseSurface,
                iconColor: isFav
                    ? colorScheme.onSecondaryContainer
                    : colorScheme.onSurfaceVariant,
              );
            }),
          ),
      ],
    );
  }

  Widget _buildInfoPanel(bool isPortrait, PgcInfoModel item) {
    if (introController.isPgc) {
      Widget subBtn() => Obx(
        () {
          final isFollowed = introController.isFollowed.value;
          final followStatus = introController.followStatus.value;
          return FilledButton.tonal(
            style: FilledButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 10,
              ),
              visualDensity: VisualDensity.compact,
              foregroundColor: isFollowed ? colorScheme.outline : null,
              backgroundColor: isFollowed ? colorScheme.onInverseSurface : null,
            ),
            onPressed: followStatus == -1
                ? null
                : () {
                    if (isFollowed) {
                      showPgcFollowDialog(
                        context: context,
                        type: introController.pgcType,
                        followStatus: followStatus,
                        onUpdateStatus: (followStatus) {
                          if (followStatus == -1) {
                            introController.pgcDel();
                          } else {
                            introController.pgcUpdate(
                              followStatus,
                            );
                          }
                        },
                      );
                    } else {
                      introController.pgcAdd();
                    }
                  },
            child: Text(
              isFollowed
                  ? '已${introController.pgcType}'
                  : introController.pgcType,
            ),
          );
        },
      );
      Widget title() => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Expanded(
            child: Text(
              item.title!,
              style: const TextStyle(fontSize: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          subBtn(),
        ],
      );
      List<Widget> desc() => [
        Text(
          item.newEp!.desc!,
          style: TextStyle(fontSize: 12, color: colorScheme.outline),
        ),
        Text.rich(
          TextSpan(
            children: [
              if (item.areas?.isNotEmpty == true)
                TextSpan(text: '${item.areas!.first.name!}  '),
              TextSpan(
                text: item.publish!.pubTimeShow!,
              ),
            ],
          ),
          style: TextStyle(fontSize: 12, color: colorScheme.outline),
        ),
      ];
      Widget stat() => Wrap(
        spacing: 6,
        runSpacing: 2,
        children: [
          StatWidget(type: .play, value: item.stat!.view),
          StatWidget(type: .danmaku, value: item.stat!.danmaku),
          if (!isPortrait) ...desc(),
        ],
      );
      return GestureDetector(
        onTap: () => widget.showIntroDetail(
          item,
          introController.videoTags.value,
        ),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 153,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(),
              stat(),
              const SizedBox(height: 5),
              if (isPortrait) ...desc(),
              const SizedBox(height: 5),
              Expanded(
                child: Text(
                  '简介：${item.evaluate}',
                  style: TextStyle(fontSize: 13, color: colorScheme.outline),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // pugv
    Widget upInfo(
      int mid,
      String avatar,
      String name, {
      String? role,
      bool flexible = false,
    }) {
      final infoColumn = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: flexible ? 1 : null,
            overflow: flexible ? TextOverflow.ellipsis : null,
          ),
          if (role != null && role.isNotEmpty)
            Text(
              role,
              maxLines: flexible ? 1 : null,
              overflow: flexible ? TextOverflow.ellipsis : null,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.outline,
              ),
            ),
        ],
      );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Get.toNamed('/member?mid=$mid'),
        child: Row(
          spacing: 8,
          mainAxisSize: MainAxisSize.min,
          children: [
            NetworkImgLayer(
              src: avatar,
              width: 35,
              height: 35,
              type: ImageType.avatar,
            ),
            flexible ? Flexible(child: infoColumn) : infoColumn,
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.cooperators?.isNotEmpty == true) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 25,
              children: item.cooperators!.map((e) {
                return upInfo(e.mid!, e.avatar!, e.nickName!, role: e.role);
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),
        ] else if (item.upInfo?.mid != null) ...[
          upInfo(
            item.upInfo!.mid!,
            item.upInfo!.avatar!,
            item.upInfo!.uname!,
            flexible: true,
          ),
          const SizedBox(height: 6),
        ],
        Text(
          item.title!,
          style: const TextStyle(fontSize: 16),
        ),
        if (item.subtitle?.isNotEmpty == true) ...[
          const SizedBox(height: 5),
          Text(
            item.subtitle!,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget actionGrid(PgcStat stat, PgcIntroController introController) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final minItemWidth = MediaQuery.textScalerOf(context)
            .scale(48.0)
            .clamp(48.0, 72.0);
        final minWidth = minItemWidth * 6;
        final row = SizedBox(
          height: 48,
          width: math.max(constraints.maxWidth, minWidth),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Obx(
                () => ActionItem(
                  animation: introController.tripleAnimation,
                  icon: const Icon(FontAwesomeIcons.thumbsUp),
                  selectIcon: const Icon(FontAwesomeIcons.solidThumbsUp),
                  selectStatus: introController.hasLike.value,
                  semanticsLabel: '点赞',
                  text: NumUtils.numFormat(stat.like),
                  onStartTriple: introController.onStartTriple,
                  onCancelTriple: introController.onCancelTriple,
                ),
              ),
              Obx(
                () => ActionItem(
                  animation: introController.tripleAnimation,
                  icon: const Icon(FontAwesomeIcons.b),
                  selectIcon: const Icon(FontAwesomeIcons.b),
                  onTap: introController.actionCoinVideo,
                  selectStatus: introController.hasCoin,
                  semanticsLabel: '投币',
                  text: NumUtils.numFormat(stat.coin),
                ),
              ),
              Obx(
                () => ActionItem(
                  animation: introController.tripleAnimation,
                  icon: const Icon(FontAwesomeIcons.star),
                  selectIcon: const Icon(FontAwesomeIcons.solidStar),
                  onTap: () => introController.showFavBottomSheet(context),
                  onLongPress: () => introController.showFavBottomSheet(
                    context,
                    isLongPress: true,
                  ),
                  selectStatus: introController.hasFav.value,
                  semanticsLabel: '收藏',
                  text: NumUtils.numFormat(stat.favorite),
                ),
              ),
              ActionItem(
                icon: const Icon(CustomIcons.download),
                onTap: () => videoDetailCtr.onDownload(context),
                text: '缓存',
                semanticsLabel: '缓存',
              ),
              Obx(
                () => ActionItem(
                  icon: const Icon(FontAwesomeIcons.clock),
                  selectIcon: const Icon(FontAwesomeIcons.solidClock),
                  onTap: () =>
                      introController.handleAction(introController.viewLater),
                  selectStatus: introController.hasLater.value,
                  semanticsLabel: '再看',
                  text: '再看',
                ),
              ),
              ActionItem(
                icon: const Icon(FontAwesomeIcons.shareFromSquare),
                onTap: () => introController.actionShareVideo(context),
                selectStatus: false,
                semanticsLabel: '转发',
                text: NumUtils.numFormat(stat.share),
              ),
            ],
          ),
        );
        if (constraints.maxWidth < minWidth) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: row,
          );
        }
        return row;
      },
    );
  }
}
