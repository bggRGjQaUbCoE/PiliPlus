import 'dart:io' show File;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/gesture/tap_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/image_viewer/hero.dart';
import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show platformClampingPhysics;
import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pb.dart'
    show PlaylistSource, ListOrder, DetailItem;
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart'
    show BiliDownloadEntryInfo;
import 'package:PiliPlus/pages/audio/audio_layout.dart';
import 'package:PiliPlus/pages/audio/base_controller.dart';
import 'package:PiliPlus/pages/audio/offline_controller.dart';
import 'package:PiliPlus/pages/audio/online_controller.dart';
import 'package:PiliPlus/pages/audio/volume_button.dart';
import 'package:PiliPlus/pages/setting/models/play_settings.dart'
    show showPlayerVolumeDialog;
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart'
    show HeaderControlState;
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart';
import 'package:PiliPlus/utils/colors.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide DraggableScrollableSheet;
import 'package:path/path.dart' as path;

class AudioPage extends StatefulWidget {
  const AudioPage({super.key});

  @override
  State<AudioPage> createState() => _AudioPageState();

  static Future<void>? toAudioPage({
    int? id,
    int? oid,
    List<int>? subId,
    int? itemType,
    PlaylistSource? from,
    String? heroTag,
    Duration? start,
    String? audioUrl,
    bool? grpc,
    int? extraId,
    // offline
    bool offline = false,
    int? cid,
    int? index,
    List<BiliDownloadEntryInfo>? playlist,
  }) {
    assert(offline || (oid != null && itemType != null && from != null));
    return Get.toNamed(
      '/audio',
      arguments: {
        'id': ?id,
        'oid': ?oid,
        'subId': ?subId,
        'from': ?from,
        'itemType': ?itemType,
        'heroTag': ?heroTag,
        'start': ?start,
        'audioUrl': ?audioUrl,
        'grpc': ?grpc,
        'extraId': ?extraId,
        // offline
        'offline': offline,
        'cid': ?cid,
        'index': ?index,
        'playlist': ?playlist,
      },
    );
  }
}

extension _ListOrderExt on ListOrder {
  String get title => const ['无序', '正序', '倒序', '随机'][value];
}

class _AudioPageState extends State<AudioPage> {
  late final bool _isOnline;
  late final BaseAudioController _controller;
  late final OnlineAudioController _onlineController;
  late final OfflineAudioController _offlineController;
  late ColorScheme colorScheme;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments as Map;
    if (_isOnline = !args['offline']) {
      _controller = _onlineController = Get.put(
        OnlineAudioController(),
        tag: Utils.generateRandomString(8),
      );
    } else {
      _controller = _offlineController = Get.put(OfflineAudioController());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.didChangeDependencies(context);
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: _buildAppBar(),
      body: ViewSafeArea.horizontal(
        bottom: true,
        minLeft: 20,
        minRight: 20,
        minBottom: 30,
        child: AudioLayout(
          left: _isOnline ? _buildOnlineInfo() : _buildOfflineInfo(),
          right: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [
              if (_isOnline)
                Obx(() {
                  final audioItem = _onlineController.audioItem.value;
                  if (audioItem != null) {
                    return _buildActions(audioItem);
                  }
                  return const SizedBox.shrink();
                }),
              const SizedBox(height: 25),
              _buildProgressBar(),
              _buildDuration(),
              _buildControls(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return AppBar(
      actions: [
        if (_controller.isUgc && _controller.enableBlock)
          Obx(() {
            if (_controller.segmentProgressList.isNotEmpty) {
              return IconButton(
                tooltip: '片段信息',
                onPressed: _controller.showSBDetail,
                icon: const Icon(MdiIcons.advertisements, size: 22),
              );
            }
            return const SizedBox.shrink();
          }),
        if (_isOnline)
          Builder(
            builder: (context) {
              return PopupMenuButton<ListOrder>(
                tooltip: '排序',
                icon: const Icon(Icons.sort, size: 22),
                initialValue: _onlineController.order,
                onSelected: (value) {
                  _onlineController.onChangeOrder(value);
                  context.refresh();
                },
                itemBuilder: (context) => ListOrder.values
                    .map((e) => PopupMenuItem(value: e, child: Text(e.title)))
                    .toList(),
              );
            },
          ),
        IconButton(
          tooltip: '定时关闭',
          onPressed: () => shutdownTimerService
            ..onPause ??= _controller.onPause
            ..isPlaying ??= _controller.isPlaying
            ..showScheduleExitDialog(context),
          icon: const Icon(Icons.schedule, size: 22),
        ),
        IconButton(
          tooltip: '更多',
          onPressed: _showMore,
          icon: const Icon(Icons.more_vert, size: 22),
        ),
        const SizedBox(width: 5),
      ],
    );
  }

  void _showOfflinePlaylist() {
    final playlist = _offlineController.playlist;
    if (playlist == null || playlist.isEmpty) return;
    const kTileHeight = 45.0;
    final scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final positon = scrollController.position;
      final (double offset, double remain) = calcFixedItemOffset(
        topPadding: 0,
        extent: kTileHeight,
        index: _offlineController.index!,
        itemCount: _offlineController.playlist!.length,
      );
      final adjustOffset = adjustScrollOffset(
        offset: offset,
        remain: remain,
        extent: kTileHeight,
        viewportDimension: positon.viewportDimension,
      );
      positon.jumpTo(adjustOffset);
    });
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(),
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        Widget child = CustomScrollView(
          controller: scrollController,
          slivers: [
            ViewSliverSafeArea.bottom(
              sliver: SliverFixedExtentList.builder(
                itemExtent: kTileHeight,
                itemCount: playlist.length,
                itemBuilder: (_, index) {
                  final isCurr = index == _offlineController.index;
                  final item = playlist[index];
                  Widget? subtitle;
                  if (item.pageData?.part case final part?) {
                    if (part != item.title) {
                      subtitle = Text(
                        part,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      );
                    }
                  } else if (item.ep?.showTitle case final showTitle?) {
                    subtitle = Text(
                      showTitle,
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    );
                  }
                  return ListTile(
                    dense: true,
                    minTileHeight: kTileHeight,
                    minVerticalPadding: 2,
                    onTap: () {
                      Get.back();
                      if (!isCurr) {
                        _offlineController.playIndex(index);
                      }
                    },
                    title: Text.rich(
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: isCurr
                          ? TextStyle(
                              fontSize: 14,
                              color: colorScheme.primary,
                              fontWeight: .bold,
                            )
                          : const TextStyle(fontSize: 14),
                      TextSpan(
                        children: [
                          if (isCurr) ...[
                            WidgetSpan(
                              alignment: .bottom,
                              child: Image.asset(
                                Assets.livingStatic,
                                width: 16,
                                height: 16,
                                cacheWidth: 16.cacheSize(context),
                                color: colorScheme.primary,
                              ),
                            ),
                            const TextSpan(text: '  '),
                          ],
                          TextSpan(text: item.title),
                        ],
                      ),
                    ),
                    subtitle: subtitle,
                    trailing: isCurr
                        ? null
                        : iconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              if (index < _offlineController.index!) {
                                _offlineController.index -= 1;
                              }
                              playlist.removeAt(index);
                              context.refresh();
                            },
                            iconColor: colorScheme.outline,
                            size: 28,
                            iconSize: 18,
                          ),
                  );
                },
              ),
            ),
          ],
        );
        return ModalBottomSheetLayout.all(
          child: Column(
            children: [
              InkWell(
                onTap: Get.back,
                borderRadius: Style.bottomSheetRadius,
                child: SizedBox(
                  height: 35,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: colorScheme.outline,
                        borderRadius: const .all(.circular(3)),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: child),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.1),
              ),
              ViewSafeArea.bottom(
                child: InkWell(
                  onTap: Get.back,
                  child: SizedBox(
                    height: 45,
                    child: Center(
                      child: Text(
                        '关闭',
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ).whenComplete(scrollController.dispose);
  }

  void _showOnlinePlaylist() {
    final playlist = _onlineController.playlist;
    if (playlist == null || playlist.isEmpty) return;
    const kTileHeight = 45.0;
    final scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final positon = scrollController.position;
      final currItem = playlist[_onlineController.index!];
      final (double offset, double remain) = calcFixedItemOffset(
        topPadding: 0,
        extent: kTileHeight,
        index: _onlineController.index!,
        itemCount: _onlineController.playlist!.length,
      );
      final adjustOffset = adjustScrollOffset(
        offset: offset,
        remain:
            remain +
            // expand
            (currItem.parts.length > 1
                ? currItem.parts.length * kTileHeight
                : 0),
        extent: kTileHeight,
        viewportDimension: positon.viewportDimension,
      );
      positon.jumpTo(adjustOffset);
    });
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(),
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        Widget child = CustomScrollView(
          controller: scrollController,
          physics: _onlineController.reachStart
              ? null
              : const AlwaysScrollableScrollPhysics(),
          slivers: [
            ViewSliverSafeArea.bottom(
              sliver: SliverList.builder(
                itemCount: playlist.length,
                itemBuilder: (_, index) {
                  if (index == playlist.length - 1) {
                    _onlineController.loadNext(context);
                  }
                  final isCurr = index == _onlineController.index;
                  final item = playlist[index];
                  if (item.parts.length > 1) {
                    final subId = _onlineController.subId.firstOrNull;
                    return ExpansionTile(
                      dense: true,
                      minTileHeight: kTileHeight,
                      initiallyExpanded: isCurr,
                      collapsedIconColor: isCurr ? colorScheme.primary : null,
                      iconColor: isCurr ? null : colorScheme.onSurfaceVariant,
                      title: Text(
                        item.arc.title,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: isCurr
                            ? TextStyle(
                                fontSize: 14,
                                color: colorScheme.primary,
                                fontWeight: .bold,
                              )
                            : const TextStyle(fontSize: 14),
                      ),
                      trailing: isCurr
                          ? null
                          : iconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                if (index < _onlineController.index!) {
                                  _onlineController.index -= 1;
                                }
                                playlist.removeAt(index);
                                context.refresh();
                              },
                              iconColor: colorScheme.outline,
                              size: 28,
                              iconSize: 18,
                            ),
                      children: item.parts.map((e) {
                        final isCurr = e.subId == subId;
                        return ListTile(
                          dense: true,
                          minTileHeight: kTileHeight,
                          contentPadding: const EdgeInsetsDirectional.only(
                            start: 56.0,
                            end: 24.0,
                          ),
                          onTap: () {
                            Get.back();
                            if (!isCurr) {
                              _onlineController.playIndex(
                                index,
                                subId: [e.subId],
                              );
                            }
                          },
                          title: Text.rich(
                            maxLines: 1,
                            overflow: .ellipsis,
                            style: isCurr
                                ? TextStyle(
                                    fontSize: 14,
                                    color: colorScheme.primary,
                                    fontWeight: .bold,
                                  )
                                : TextStyle(
                                    fontSize: 14,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            TextSpan(
                              children: [
                                if (isCurr) ...[
                                  WidgetSpan(
                                    alignment: .bottom,
                                    child: Image.asset(
                                      Assets.livingStatic,
                                      width: 16,
                                      height: 16,
                                      cacheWidth: 16.cacheSize(context),
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                  const TextSpan(text: '  '),
                                ],
                                TextSpan(text: e.title),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  }
                  return ListTile(
                    dense: true,
                    minTileHeight: kTileHeight,
                    onTap: () {
                      Get.back();
                      if (!isCurr) {
                        _onlineController.playIndex(index);
                      }
                    },
                    title: Text.rich(
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: isCurr
                          ? TextStyle(
                              fontSize: 14,
                              color: colorScheme.primary,
                              fontWeight: .bold,
                            )
                          : const TextStyle(fontSize: 14),
                      TextSpan(
                        children: [
                          if (isCurr) ...[
                            WidgetSpan(
                              alignment: .bottom,
                              child: Image.asset(
                                Assets.livingStatic,
                                width: 16,
                                height: 16,
                                cacheWidth: 16.cacheSize(context),
                                color: colorScheme.primary,
                              ),
                            ),
                            const TextSpan(text: '  '),
                          ],
                          TextSpan(
                            text: item.arc.title,
                          ),
                        ],
                      ),
                    ),
                    trailing: isCurr
                        ? null
                        : iconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              if (index < _onlineController.index!) {
                                _onlineController.index -= 1;
                              }
                              playlist.removeAt(index);
                              context.refresh();
                            },
                            iconColor: colorScheme.outline,
                            size: 28,
                            iconSize: 18,
                          ),
                  );
                },
              ),
            ),
          ],
        );
        if (!_onlineController.reachStart) {
          child = refreshIndicator(
            onRefresh: () => _onlineController.loadPrev(context),
            isClampingScrollPhysics: true,
            child: child,
          );
        }
        return ModalBottomSheetLayout.all(
          child: Column(
            children: [
              InkWell(
                onTap: Get.back,
                borderRadius: Style.bottomSheetRadius,
                child: SizedBox(
                  height: 35,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: colorScheme.outline,
                        borderRadius: const .all(.circular(3)),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: child),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.1),
              ),
              ViewSafeArea.bottom(
                child: InkWell(
                  onTap: Get.back,
                  child: SizedBox(
                    height: 45,
                    child: Center(
                      child: Text(
                        '关闭',
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ).whenComplete(scrollController.dispose);
  }

  void _showPlaySettings() {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(),
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        final child = Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            InkWell(
              onTap: Get.back,
              borderRadius: Style.bottomSheetRadius,
              child: SizedBox(
                height: 35,
                child: Center(
                  child: Container(
                    width: 32,
                    height: 3,
                    decoration: BoxDecoration(
                      color: colorScheme.outline,
                      borderRadius: const .all(.circular(3)),
                    ),
                  ),
                ),
              ),
            ),
            ViewSafeArea.bottom(
              minTop: 12,
              minLeft: 20,
              minRight: 20,
              minBottom: 20,
              child: Column(
                spacing: 12,
                crossAxisAlignment: .start,
                children: [
                  Builder(
                    builder: (context) => Column(
                      spacing: 12,
                      crossAxisAlignment: .start,
                      children: [
                        Text('播放倍速(${_controller.speed})'),
                        Slider(
                          padding: .zero,
                          min: 0.5,
                          max: 2.0,
                          divisions: 15,
                          value: _controller.speed,
                          onChanged: (value) {
                            _controller.speed = value.toPrecision(1);
                            context.refresh();
                          },
                          onChangeEnd: (_) =>
                              _controller.setSpeed(_controller.speed),
                        ),
                      ],
                    ),
                  ),
                  const Text('播放模式'),
                  Row(
                    mainAxisAlignment: .spaceAround,
                    children: PlayRepeat.values
                        .take(4)
                        .map(
                          (e) => _playModeWidget(
                            colorScheme: colorScheme,
                            playMode: e,
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
          ],
        );
        return ModalBottomSheetLayout.width(child: child);
      },
    );
  }

  Widget _playModeWidget({
    required ColorScheme colorScheme,
    required PlayRepeat playMode,
  }) {
    final isCurr = playMode == _controller.playMode.value;
    final color = isCurr ? colorScheme.primary : colorScheme.outline;
    return GestureDetector(
      behavior: .opaque,
      onTap: () {
        Get.back();
        if (!isCurr) {
          _controller.playMode.value = playMode;
          GStorage.setting.put(SettingBoxKey.audioPlayMode, playMode.index);
        }
      },
      child: Column(
        spacing: 6,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: .circle,
              color: isCurr
                  ? colorScheme.primary.withValues(alpha: 0.15)
                  : colorScheme.onInverseSurface.withValues(alpha: 0.8),
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(
                size: 26,
                playMode.icon,
                color: color,
              ),
            ),
          ),
          Text(
            playMode.label,
            style: TextStyle(fontSize: 13, color: color),
          ),
        ],
      ),
    );
  }

  void _showMore() {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(),
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        final child = ViewSafeArea.bottom(
          minBottom: 20,
          child: Column(
            mainAxisSize: .min,
            children: [
              InkWell(
                onTap: Get.back,
                borderRadius: Style.bottomSheetRadius,
                child: SizedBox(
                  height: 35,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: colorScheme.outline,
                        borderRadius: const .all(.circular(3)),
                      ),
                    ),
                  ),
                ),
              ),
              if (_controller.isUgc)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.warning_amber_rounded, size: 20),
                  title: const Text('举报', style: TextStyle(fontSize: 14)),
                  onTap: () {
                    Get.back();
                    PageUtils.reportVideo(
                      _isOnline
                          ? _onlineController.oid
                          : _offlineController.audioItem.rawValue!.avid,
                    );
                  },
                ),
              if (_controller.player case final player?) ...[
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.info_outline, size: 20),
                  title: const Text('播放信息', style: TextStyle(fontSize: 14)),
                  onTap: () {
                    Get.back();
                    HeaderControlState.showPlayerInfo(
                      context,
                      player: player,
                    );
                  },
                ),
                if (PlatformUtils.isMobile)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.volume_up, size: 20),
                    title: Text(
                      '播放器音量: ${player.getProperty('volume').subLength(3)}%',
                      style: const TextStyle(fontSize: 14),
                    ),
                    onTap: () {
                      Get.back();
                      showPlayerVolumeDialog(
                        context,
                        () {},
                        onChanged: player.setVolume,
                      );
                    },
                  ),
              ],
            ],
          ),
        );
        return ModalBottomSheetLayout.width(child: child);
      },
    );
  }

  Widget _buildActions(DetailItem audioItem) {
    return SizedBox(
      height: 48,
      child: Row(
        crossAxisAlignment: .start,
        children: [
          Obx(
            () => ActionItem(
              animation: _onlineController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.thumbsUp),
              selectIcon: const Icon(
                FontAwesomeIcons.solidThumbsUp,
              ),
              selectStatus: _onlineController.hasLike.value,
              semanticsLabel: '点赞',
              text: NumUtils.numFormat(audioItem.stat.like),
              onStartTriple: _onlineController.onStartTriple,
              onCancelTriple: _onlineController.onCancelTriple,
            ),
          ),
          Obx(
            () => ActionItem(
              animation: _onlineController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.b),
              selectIcon: const Icon(FontAwesomeIcons.b),
              onTap: _onlineController.actionCoinVideo,
              selectStatus: _onlineController.hasCoin,
              semanticsLabel: '投币',
              text: NumUtils.numFormat(
                audioItem.stat.coin,
              ),
            ),
          ),
          Obx(
            () => ActionItem(
              animation: _onlineController.tripleAnimation,
              icon: const Icon(FontAwesomeIcons.star),
              selectIcon: const Icon(
                FontAwesomeIcons.solidStar,
              ),
              onTap: () => _onlineController.showFavBottomSheet(context),
              onLongPress: () => _onlineController.showFavBottomSheet(
                context,
                isLongPress: true,
              ),
              selectStatus: _onlineController.hasFav.value,
              semanticsLabel: '收藏',
              text: NumUtils.numFormat(
                audioItem.stat.favourite,
              ),
            ),
          ),
          ActionItem(
            icon: const Icon(FontAwesomeIcons.comment),
            onTap: _onlineController.showReply,
            semanticsLabel: '评论',
            text: NumUtils.numFormat(
              audioItem.stat.reply,
            ),
          ),
          ActionItem(
            icon: const Icon(
              FontAwesomeIcons.shareFromSquare,
            ),
            onTap: () => _onlineController.actionShareVideo(context),
            selectStatus: false,
            semanticsLabel: '分享',
            text: NumUtils.numFormat(
              audioItem.stat.share,
            ),
          ),
          if (audioItem.associatedItem.hasOid() &&
              audioItem.associatedItem.subId.isNotEmpty)
            ActionItem(
              icon: const Icon(FontAwesomeIcons.circlePlay),
              onTap: () {
                _controller.onPause();
                PageUtils.toVideoPage(
                  cid: audioItem.associatedItem.subId.first.toInt(),
                  aid: audioItem.associatedItem.oid.toInt(),
                );
              },
              selectStatus: false,
              semanticsLabel: '看MV',
              text: '看MV',
            ),
        ],
      ),
    );
  }

  void _onDragStart(ThumbDragDetails details) {
    _controller
      ..isDragging = true
      ..position.value = details.seconds;
  }

  void _onDragUpdate(ThumbDragDetails details) {
    _controller.position.value = details.seconds;
  }

  void _onSeek(int milliseconds) {
    _controller
      ..isDragging = false
      ..onSeek(Duration(milliseconds: milliseconds));
  }

  Widget _buildProgressBar() {
    final primary = colorScheme.primary;
    final thumbGlowColor = primary.withAlpha(80);
    final baseBarColor = colorScheme.isDark
        ? Colours.white20
        : const Color(0x33999999);
    Widget child = Obx(
      () => ProgressBar(
        progress: _controller.position.value,
        total: _controller.duration.value,
        baseBarColor: baseBarColor,
        progressBarColor: primary,
        bufferedBarColor: Colors.transparent,
        thumbColor: primary,
        thumbGlowColor: thumbGlowColor,
        thumbGlowRadius: 0,
        thumbRadius: 6,
        onDragStart: _onDragStart,
        onDragUpdate: _onDragUpdate,
        onSeek: _onSeek,
      ),
    );
    if (_controller.isUgc && _controller.enableBlock) {
      child = Stack(
        children: [
          child,
          Positioned(
            left: 0,
            right: 0,
            bottom: 3.5,
            child: Obx(
              () {
                if (_controller.segmentProgressList.isNotEmpty) {
                  return SegmentProgressBar(
                    height: 5,
                    segments: _controller.segmentProgressList,
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ],
      );
    }
    if (kDebugMode || PlatformUtils.isDesktop) {
      child = Row(
        spacing: 10,
        children: [
          Expanded(child: child),
          VolumeButton(controller: _controller),
        ],
      );
    }
    return child;
  }

  Widget _buildDuration() {
    return SizedBox(
      height: 30,
      child: DefaultTextStyle(
        style: TextStyle(fontSize: 13, color: colorScheme.outline),
        child: Row(
          mainAxisAlignment: .spaceBetween,
          children: [
            Obx(() {
              final position = _controller.position.value;
              if (_controller.player != null) {
                return Text(
                  DurationUtils.formatDuration(position),
                );
              }
              return const SizedBox.shrink();
            }),
            Obx(() {
              final duration = _controller.duration.value;
              if (_controller.player != null) {
                return Text(
                  DurationUtils.formatDuration(duration),
                );
              }
              return const SizedBox.shrink();
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildControls() {
    return Row(
      mainAxisAlignment: .spaceEvenly,
      children: [
        Obx(
          () => IconButton(
            onPressed: _showPlaySettings,
            icon: Icon(
              size: 26,
              _controller.playMode.value.icon,
            ),
          ),
        ),
        IconButton(
          onPressed: _controller.playPrev,
          icon: const Icon(
            size: 40,
            Icons.skip_previous_rounded,
          ),
        ),
        IconButton(
          onPressed: _controller.playOrPause,
          icon: AnimatedIcon(
            size: 40,
            icon: AnimatedIcons.play_pause,
            progress: _controller.animController,
          ),
        ),
        IconButton(
          onPressed: _controller.playNext,
          icon: const Icon(
            size: 40,
            Icons.skip_next_rounded,
          ),
        ),
        IconButton(
          onPressed: _isOnline ? _showOnlinePlaylist : _showOfflinePlaylist,
          icon: const Icon(size: 26, Icons.menu_rounded),
        ),
      ],
    );
  }

  Widget _buildOfflineInfo() {
    return Obx(() {
      final audioItem = _offlineController.audioItem.value;
      if (audioItem != null) {
        final coverPath = path.join(
          audioItem.entryDirPath,
          PathUtils.coverName,
        );
        return Column(
          children: [
            Expanded(
              child: Center(
                child: ListView(
                  padding: .zero,
                  shrinkWrap: true,
                  physics: platformClampingPhysics,
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: () => PageUtils.imageView(
                          imgList: [
                            SourceModel(url: coverPath, sourceType: .fileImage),
                          ],
                        ),
                        child: fromHero(
                          tag: coverPath,
                          child: ClipRRect(
                            borderRadius: Style.mdRadius,
                            child: Image.file(
                              File(coverPath),
                              fit: .cover,
                              width: 302,
                              height: 170,
                              cacheHeight: 170.cacheSize(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SelectionText(
                      audioItem.title,
                      style: const TextStyle(height: 1.7, fontSize: 16),
                    ),
                    if (audioItem.pageData?.part case final part?)
                      if (part != audioItem.title)
                        Text(
                          part,
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    if (audioItem.ep?.showTitle case final showTitle?)
                      Text(
                        showTitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (audioItem.ownerName != null) ...[
                      GestureDetector(
                        behavior: .opaque,
                        onTap: () {
                          _controller.onPause();
                          Get.toNamed('/member?mid=${audioItem.ownerId}');
                        },
                        child: Text('UP: ${audioItem.ownerName}'),
                      ),
                      const SizedBox(height: 10),
                    ],
                    GestureDetector(
                      onTap: () => Utils.copyText(audioItem.bvid),
                      child: Text(
                        audioItem.bvid,
                        style: TextStyle(color: colorScheme.secondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    });
  }

  Widget _buildOnlineInfo() {
    return Obx(() {
      final audioItem = _onlineController.audioItem.value;
      if (audioItem != null) {
        final cover = audioItem.arc.cover.http2https;
        return Column(
          children: [
            Expanded(
              child: Center(
                child: ListView(
                  padding: .zero,
                  shrinkWrap: true,
                  physics: platformClampingPhysics,
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: () => PageUtils.imageView(
                          imgList: [SourceModel(url: cover)],
                        ),
                        child: fromHero(
                          tag: cover,
                          child: NetworkImgLayer(
                            src: cover,
                            width: _controller.isUgc ? 302 : 170,
                            height: 170,
                            isCacheWidth: false,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SelectionText(
                      audioItem.arc.title,
                      style: const TextStyle(height: 1.7, fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    if (audioItem.owner.hasName()) ...[
                      GestureDetector(
                        behavior: .opaque,
                        onTap: () {
                          _controller.onPause();
                          Get.toNamed('/member?mid=${audioItem.owner.mid}');
                        },
                        child: Row(
                          spacing: 6,
                          mainAxisSize: .min,
                          children: [
                            if (audioItem.owner.hasAvatar())
                              NetworkImgLayer(
                                src: audioItem.owner.avatar,
                                width: 22,
                                height: 22,
                                type: .avatar,
                              ),
                            Flexible(
                              child: Text(
                                audioItem.owner.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Icon(
                          size: 14,
                          Icons.headphones_outlined,
                          color: colorScheme.outline,
                        ),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text:
                                      ' ${NumUtils.numFormat(audioItem.stat.view)}   '
                                      '${DateFormatUtils.dateFormat(audioItem.arc.publish.toInt(), long: DateFormatUtils.longFormatD)}   ',
                                ),
                                TextSpan(
                                  text: audioItem.arc.displayedOid,
                                  style: TextStyle(
                                    color: colorScheme.secondary,
                                  ),
                                  recognizer: NoDeadlineTapGestureRecognizer()
                                    ..onTap = () => Utils.copyText(
                                      audioItem.arc.displayedOid,
                                    ),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.outline,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (audioItem.arc.hasDesc()) ...[
                      const SizedBox(height: 10),
                      SelectionText(audioItem.arc.desc),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    });
  }
}

extension on PlayRepeat {
  IconData get icon => switch (this) {
    .pause => Icons.pause_rounded,
    .listOrder => Icons.keyboard_double_arrow_right_rounded,
    .singleCycle => Icons.play_circle_outline_rounded,
    .listCycle => Icons.sync_rounded,
    .autoPlayRelated => throw UnimplementedError(),
  };
}
