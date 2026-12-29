import 'dart:async' show StreamSubscription;
import 'dart:io' show File;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

class LocalIntroPanel extends StatefulWidget {
  const LocalIntroPanel({
    super.key,
    this.dismissOnChanged = false,
  });

  final bool dismissOnChanged;

  @override
  State<LocalIntroPanel> createState() => _LocalIntroPanelState();
}

class _LocalIntroPanelState extends State<LocalIntroPanel> {
  late final LocalIntroController _controller;
  late final StreamSubscription _listener;

  late ThemeData theme;
  ColorScheme get colorScheme => theme.colorScheme;

  @override
  void initState() {
    super.initState();
    _controller = Get.putOrFind(
      LocalIntroController.new,
      tag: Get.arguments['heroTag'],
    );
    _listener = _controller.index.listen((_) => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
  }

  @override
  void dispose() {
    _listener.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currIndex = _controller.index.value;
    return SliverFixedExtentList.builder(
      itemExtent: 112,
      itemCount: _controller.list.length,
      itemBuilder: (context, index) {
        final item = _controller.list[index];
        return _buildItem(currIndex == index, index, item);
      },
    );
  }

  Widget _buildItem(
    bool isCurr,
    int index,
    BiliDownloadEntryInfo entry,
  ) {
    final outline = colorScheme.outline;
    final cover = File(path.join(entry.entryDirPath, PathUtils.coverName));
    final cacheWidth = entry.pageData?.isCacheWidth ?? false;
    return Padding(
      padding: const .only(bottom: 2),
      child: Material(
        type: .transparency,
        child: InkWell(
          onTap: () {
            if (isCurr) return;
            if (widget.dismissOnChanged) Get.back();
            _controller.playIndex(index, entry: entry);
          },
          child: Padding(
            padding: const .symmetric(
              horizontal: Style.safeSpace,
              vertical: 5,
            ),
            child: Row(
              spacing: 10,
              children: [
                Stack(
                  clipBehavior: .none,
                  children: [
                    cover.existsSync()
                        ? ClipRRect(
                            borderRadius: Style.mdRadius,
                            child: Image.file(
                              cover,
                              width: 160,
                              height: 100,
                              fit: .cover,
                              cacheWidth: cacheWidth
                                  ? 160.cacheSize(context)
                                  : null,
                              cacheHeight: cacheWidth
                                  ? null
                                  : 110.cacheSize(context),
                            ),
                          )
                        : NetworkImgLayer(
                            src: entry.cover,
                            width: 160,
                            height: 100,
                          ),
                    PBadge(
                      text: DurationUtils.formatDuration(
                        entry.totalTimeMilli ~/ 1000,
                      ),
                      right: 6.0,
                      bottom: 6.0,
                      type: .gray,
                    ),
                    entry.qaBadge,
                  ],
                ),
                Expanded(
                  child: Stack(
                    clipBehavior: .none,
                    children: [
                      Column(
                        spacing: 5,
                        crossAxisAlignment: .start,
                        children: [
                          Text(
                            entry.title,
                            textAlign: .start,
                            style: TextStyle(
                              height: 1.42,
                              letterSpacing: 0.3,
                              color: isCurr ? colorScheme.primary : null,
                              fontWeight: isCurr ? theme.bold : null,
                            ),
                            maxLines: entry.ep != null ? 1 : 2,
                            overflow: .ellipsis,
                          ),
                          if (entry.pageData?.part case final part?)
                            if (part != entry.title)
                              Text(
                                part,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                          if (entry.ep?.showTitle case final showTitle?)
                            Text(
                              showTitle,
                              maxLines: 2,
                              overflow: .ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                      if (entry.ownerName case final ownerName?)
                        Align(
                          alignment: .bottomLeft,
                          child: Text(
                            ownerName,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1,
                              color: outline,
                            ),
                          ),
                        ),
                      Align(
                        alignment: .bottomRight,
                        child: entry.moreBtn(colorScheme),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
