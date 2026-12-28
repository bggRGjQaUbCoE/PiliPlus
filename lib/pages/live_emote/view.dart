import 'dart:math';

import 'package:PiliPlus/common/widgets/emote_tooltip_builder.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show tabBarView, platformClampingPhysics;
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/image_type.dart';
import 'package:PiliPlus/models_new/live/live_emote/datum.dart';
import 'package:PiliPlus/models_new/live/live_emote/emoticon.dart';
import 'package:PiliPlus/pages/live_emote/controller.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveEmotePanel extends StatefulWidget {
  final int roomId;
  final Function(Emoticon emote, double? width, double? height) onChoose;
  final ValueChanged<Emoticon> onSendEmoticonUnique;
  const LiveEmotePanel({
    super.key,
    required this.roomId,
    required this.onChoose,
    required this.onSendEmoticonUnique,
  });

  @override
  State<LiveEmotePanel> createState() => _LiveEmotePanelState();
}

class _LiveEmotePanelState extends State<LiveEmotePanel>
    with AutomaticKeepAliveClientMixin {
  late final LiveEmotePanelController _emotePanelController;

  @override
  void initState() {
    super.initState();
    _emotePanelController = Get.put(
      LiveEmotePanelController(widget.roomId),
      tag: widget.roomId.toString(),
    );
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Obx(() => _buildBody(_emotePanelController.loadingState.value));
  }

  Widget _buildBody(LoadingState<List<LiveEmoteDatum>?> loadingState) {
    late final theme = Theme.of(context);
    return switch (loadingState) {
      Loading() => m3eLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? Column(
                children: [
                  Expanded(
                    child: tabBarView(
                      controller: _emotePanelController.tabController,
                      children: response.map(
                        (item) {
                          final emote = item.emoticons;
                          if (emote == null || emote.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          final first = emote.first;
                          final widthFac = first.width == null
                              ? 1.0
                              : max(1.0, first.width! / 80);
                          final heightFac = first.height == null
                              ? 1.0
                              : max(1.0, first.height! / 80);
                          final width = widthFac * 38;
                          final height = heightFac * 38;
                          return GridView.builder(
                            physics: platformClampingPhysics,
                            padding: const .all(12),
                            gridDelegate:
                                SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: widthFac * 40,
                                  mainAxisExtent: heightFac * 40,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                            itemCount: emote.length,
                            itemBuilder: (context, index) {
                              final e = emote[index];
                              final hasPerm = e.perm != 0;

                              Widget child = emoteTooltipBuilder(
                                enable: true,
                                size: 70,
                                colorScheme: theme.colorScheme,
                                url: e.url,
                                emote: e.emoji,
                                triggerMode: kTriggerMode,
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: NetworkImgLayer(
                                    fit: BoxFit.contain,
                                    src: e.url,
                                    width: width,
                                    height: height,
                                    type: ImageType.emote,
                                    quality: item.pkgType == 3 ? 1 : 80,
                                    color: hasPerm ? null : Colors.black38,
                                    colorBlendMode: hasPerm ? null : .srcATop,
                                  ),
                                ),
                              );

                              if (e.unlockShowText?.isNotEmpty ?? false) {
                                child = Stack(
                                  clipBehavior: .none,
                                  children: [
                                    child,
                                    Positioned(
                                      right: 0,
                                      top: 0,
                                      child: Container(
                                        padding: const .all(2),
                                        decoration: BoxDecoration(
                                          borderRadius: const .all(
                                            .circular(2),
                                          ),
                                          color:
                                              e.unlockShowColor != null &&
                                                  e.unlockShowColor != '#FF6699'
                                              ? ColourUtils.parseColor(
                                                  e.unlockShowColor!,
                                                )
                                              : theme.colorScheme.btnColor,
                                        ),
                                        child: Text(
                                          e.unlockShowText!,
                                          style: const TextStyle(
                                            height: 1,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }
                              if (hasPerm) {
                                child = InkWell(
                                  borderRadius: const BorderRadius.all(
                                    Radius.circular(6),
                                  ),
                                  onTap: () {
                                    if (item.pkgType == 3) {
                                      widget.onChoose(e, width, height);
                                    } else {
                                      widget.onSendEmoticonUnique(e);
                                    }
                                  },
                                  child: child,
                                );
                              }

                              return Material(
                                type: MaterialType.transparency,
                                child: child,
                              );
                            },
                          );
                        },
                      ).toList(),
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: theme.dividerColor.withValues(alpha: 0.1),
                  ),
                  TabBar(
                    controller: _emotePanelController.tabController,
                    padding: const EdgeInsets.only(right: 60),
                    dividerColor: Colors.transparent,
                    dividerHeight: 0,
                    isScrollable: true,
                    tabs: response
                        .map(
                          (item) => Padding(
                            padding: const EdgeInsets.all(8),
                            child: NetworkImgLayer(
                              width: 24,
                              height: 24,
                              type: ImageType.emote,
                              src: item.currentCover,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  const ViewSafeArea.bottom(),
                ],
              )
            : _errorWidget(),
      Error(:final errMsg) => _errorWidget(errMsg),
    };
  }

  Widget _errorWidget([String? errMsg]) => Center(
    child: TextButton.icon(
      onPressed: _emotePanelController.onReload,
      icon: const Icon(Icons.refresh),
      label: Text(errMsg ?? '没有数据'),
    ),
  );
}
