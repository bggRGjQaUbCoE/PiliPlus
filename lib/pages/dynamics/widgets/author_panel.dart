import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/button/style.dart';
import 'package:PiliPlus/common/widgets/dialog/report.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/author_panel_layout.dart';
import 'package:PiliPlus/pages/save_panel/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class AuthorPanel extends StatelessWidget {
  final DynamicItemModel item;
  final bool isSave;
  final bool isDetail;
  final ValueChanged<Object>? onRemove;
  final void Function(bool isTop, Object dynId)? onSetTop;
  final VoidCallback? onBlock;
  final Future<LoadingState> Function(bool isPrivate, Object dynId)?
  onSetPubSetting;
  final VoidCallback? onEdit;
  final ValueChanged<int>? onSetReplySubject;

  const AuthorPanel({
    super.key,
    required this.item,
    this.isDetail = false,
    this.onRemove,
    this.isSave = false,
    this.onSetTop,
    this.onBlock,
    this.onSetPubSetting,
    this.onEdit,
    this.onSetReplySubject,
  });

  void _toUserPage() =>
      Get.toNamed('/member?mid=${item.modules.moduleAuthor!.mid}');

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);

    final moduleAuthor = item.modules.moduleAuthor!;

    final uname = Text(
      moduleAuthor.name!,
      maxLines: 1,
      overflow: .ellipsis,
      style:
          moduleAuthor.vip != null &&
              moduleAuthor.vip!.status > 0 &&
              moduleAuthor.vip!.type == 2
          ? TextStyle(color: colorScheme.vipColor)
          : null,
    );

    final pubTime = moduleAuthor.pubTs != null
        ? isSave
              ? DateFormatUtils.format(
                  moduleAuthor.pubTs,
                  format: DateFormatUtils.longFormatDs,
                )
              : DateFormatUtils.dateFormat(moduleAuthor.pubTs)
        : moduleAuthor.pubTime;

    Widget? pubTs;
    if (pubTime != null) {
      final badgeText = moduleAuthor.badgeText;
      pubTs = Text.rich(
        maxLines: 1,
        overflow: .ellipsis,
        TextSpan(
          text:
              '$pubTime${moduleAuthor.pubAction != null ? ' ${moduleAuthor.pubAction}' : ''}',
          style: TextStyle(fontSize: 11, color: colorScheme.outline),
          children: badgeText != null && badgeText.isNotEmpty
              ? [
                  TextSpan(
                    text: '    $badgeText',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.secondary,
                    ),
                  ),
                ]
              : null,
        ),
      );
    }

    Widget? decorate, fanNum;
    final moduleTagText = !isDetail ? item.modules.moduleTag?.text : null;
    if (moduleTagText != null) {
      decorate = Container(
        padding: const .symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: const .all(.circular(4)),
          border: .all(width: 1.25, color: colorScheme.primary),
        ),
        child: Text(
          moduleTagText,
          strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 12),
          style: TextStyle(height: 1, fontSize: 12, color: colorScheme.primary),
        ),
      );
    } else {
      final deco = moduleAuthor.decorate;
      if (deco != null) {
        decorate = CachedNetworkImage(
          height: kDynDecorateHeight,
          isCacheWidth: false,
          gaplessPlayback: true,
          imageUrl: ImageUtils.safeThumbnailUrl(deco.cardUrl),
        );
        final fanNumStr = deco.fan?.numStr;
        if (fanNumStr != null && fanNumStr.isNotEmpty) {
          fanNum = Text(
            fanNumStr,
            style: TextStyle(
              height: 1,
              fontSize: 11,
              fontFamily: Assets.digitalNum,
              color: ColourUtils.parseColor(deco.fan!.color!),
            ),
          );
        }
      }
    }

    final action = !isSave
        ? SizedBox.square(
            dimension: kDynActionSize,
            child: IconButton(
              tooltip: '更多',
              onPressed: () => morePanel(context),
              icon: const Icon(Icons.more_vert_outlined, size: 18),
              style: const ButtonStyle(padding: WidgetStatePropertyAll(.zero)),
            ),
          )
        : null;

    return AuthorLayout(
      avatar: PendantAvatar(
        moduleAuthor.face,
        size: kDynAvatarSize,
        pendantImage: moduleAuthor.pendant?.image,
      ),
      uname: uname,
      subtitle: pubTs,
      fanNum: fanNum,
      decorate: decorate,
      action: action,
      toUserPage: moduleAuthor.type == 'AUTHOR_TYPE_NORMAL'
          ? _toUserPage
          : null,
    );
  }

  void morePanel(BuildContext context) {
    String? bvid;
    try {
      String? getBvid(String? type, DynamicMajorModel? major) => switch (type) {
        'DYNAMIC_TYPE_AV' => major?.archive?.bvid,
        'DYNAMIC_TYPE_UGC_SEASON' => major?.ugcSeason?.bvid,
        _ => null,
      };
      bvid = getBvid(item.type, item.modules.moduleDynamic?.major);
      if (bvid == null && item.orig != null) {
        bvid = getBvid(
          item.orig!.type,
          item.orig!.modules.moduleDynamic?.major,
        );
      }
    } catch (_) {}

    final commentType = item.basic!.commentType;

    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(),
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        final moduleAuthor = item.modules.moduleAuthor!;
        final child = ViewSafeArea.bottom(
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
                        borderRadius: const .all(.circular(1.5)),
                      ),
                    ),
                  ),
                ),
              ),
              if (bvid != null)
                ListTile(
                  onTap: () {
                    Get.back();
                    UserHttp.toViewLater(bvid: bvid);
                  },
                  minLeadingWidth: 0,
                  leading: const Icon(Icons.watch_later_outlined, size: 19),
                  title: const Text(
                    '稍后再看',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              ListTile(
                onTap: () {
                  Get.back();
                  SavePanel.toSavePanel(item: item);
                },
                minLeadingWidth: 0,
                leading: const Icon(Icons.save_alt, size: 19),
                title: const Text(
                  '保存动态',
                  style: TextStyle(fontSize: 14),
                ),
              ),
              ListTile(
                title: const Text(
                  '分享动态',
                  style: TextStyle(fontSize: 14),
                ),
                leading: const Icon(Icons.share_outlined, size: 19),
                onTap: () {
                  Get.back();
                  ShareUtils.shareText(
                    '${HttpString.opusBaseUrl}/${item.idStr}',
                  );
                },
                minLeadingWidth: 0,
              ),
              if (BiliUtils.isDynOrArticle(commentType) &&
                  item.modules.moduleDynamic?.major?.blocked == null)
                ListTile(
                  title: const Text('分享至消息', style: TextStyle(fontSize: 14)),
                  leading: const Icon(Icons.forward_to_inbox, size: 19),
                  onTap: () {
                    Get.back();
                    try {
                      final isDyn = commentType == 17;
                      final id = isDyn ? item.idStr : item.basic!.ridStr!;
                      final source = switch (commentType) {
                        11 => 2,
                        12 => 6,
                        17 => 11,
                        _ => throw UnsupportedError(commentType.toString()),
                      };
                      final moduleDynamic = item.modules.moduleDynamic!;
                      final title =
                          moduleDynamic.desc?.text ??
                          moduleDynamic.major!.opus!.summary!.text!;
                      final thumb = isDyn
                          ? moduleAuthor.face
                          : moduleDynamic.major?.opus?.pics?.firstOrNull?.url;
                      PageUtils.pmShare(
                        context,
                        content: {
                          "id": id,
                          "title": title,
                          "headline": "",
                          "source": source,
                          if (thumb?.isNotEmpty == true) "thumb": thumb,
                          "author": moduleAuthor.name,
                          "author_id": moduleAuthor.mid.toString(),
                        },
                      );
                    } catch (e) {
                      SmartDialog.showToast(e.toString());
                    }
                  },
                  minLeadingWidth: 0,
                ),
              ListTile(
                title: Text(
                  '临时屏蔽：${moduleAuthor.name}',
                  style: const TextStyle(fontSize: 14),
                ),
                leading: const Icon(Icons.visibility_off_outlined, size: 19),
                onTap: () {
                  Get.back();
                  onBlock?.call();
                  try {
                    Get.find<DynamicsController>().tempBannedList.add(
                      moduleAuthor.mid!,
                    );
                    SmartDialog.showToast(
                      '已临时屏蔽${moduleAuthor.name}(${moduleAuthor.mid!})，重启恢复',
                    );
                  } catch (_) {}
                },
                minLeadingWidth: 0,
              ),
              if (kDebugMode || moduleAuthor.mid == Accounts.main.mid) ...[
                ListTile(
                  onTap: () {
                    Get.back();
                    RequestUtils.checkCreatedDyn(
                      id: item.idStr,
                      isManual: true,
                    );
                  },
                  minLeadingWidth: 0,
                  leading: const Icon(CustomIcons.shield_published, size: 19),
                  title: const Text(
                    '检查动态',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
                if (onSetTop != null)
                  ListTile(
                    onTap: () {
                      Get.back();
                      onSetTop!(moduleAuthor.isTop ?? false, item.idStr);
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(Icons.vertical_align_top, size: 19),
                    title: Text(
                      '${moduleAuthor.isTop == true ? '取消' : ''}置顶',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                if (onSetReplySubject != null)
                  ListTile(
                    onTap: () async {
                      Get.back();
                      final res = await ReplyHttp.replyInteraction(
                        oid: item.basic!.commentIdStr!,
                        type: commentType!,
                      );
                      if (res case Success(:final response)) {
                        if (context.mounted) {
                          showDialog(
                            context: context,
                            builder: (context) {
                              final selection = response.upReplySelection;
                              final enableSelection = selection.status == 1;

                              final reply = response.upReply;
                              final enableReply = reply.status == 1;

                              return SimpleDialog(
                                clipBehavior: .hardEdge,
                                contentPadding: const .symmetric(vertical: 12),
                                children: [
                                  ListTile(
                                    dense: true,
                                    enabled: selection.canModify,
                                    title: Text(
                                      '${enableSelection ? '停止' : '开启'}评论精选',
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                    onTap: () {
                                      Get.back();
                                      onSetReplySubject!(
                                        enableSelection ? 2 : 1,
                                      );
                                    },
                                  ),
                                  ListTile(
                                    dense: true,
                                    enabled: reply.canModify,
                                    title: Text(
                                      '${enableReply ? '关闭' : '恢复'}评论',
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                    onTap: () {
                                      Get.back();
                                      onSetReplySubject!(enableReply ? 3 : 4);
                                    },
                                  ),
                                ],
                              );
                            },
                          );
                        }
                      } else {
                        res.toast();
                      }
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(
                      Icons.mark_unread_chat_alt_outlined,
                      size: 19,
                    ),
                    title: const Text(
                      '互动设置',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                if (onSetPubSetting != null)
                  ListTile(
                    onTap: () {
                      Get.back();

                      final isPrivate = moduleAuthor.badgeText != null;
                      Future<void> onTap() async {
                        Get.back();
                        if ((await onSetPubSetting!(
                          isPrivate,
                          item.idStr,
                        )).isSuccess) {
                          // ignore: use_build_context_synchronously
                          context.refresh();
                        }
                      }

                      showDialog(
                        context: context,
                        builder: (context) => SimpleDialog(
                          clipBehavior: .hardEdge,
                          contentPadding: const .symmetric(vertical: 12),
                          children: [
                            ListTile(
                              dense: true,
                              enabled: isPrivate,
                              title: const Text(
                                '所有用户可见',
                                style: TextStyle(fontSize: 14),
                              ),
                              onTap: onTap,
                            ),
                            ListTile(
                              dense: true,
                              enabled: !isPrivate,
                              title: const Text(
                                '仅自己可见',
                                style: TextStyle(fontSize: 14),
                              ),
                              onTap: onTap,
                            ),
                          ],
                        ),
                      );
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(Icons.visibility, size: 19),
                    title: const Text('可见范围', style: TextStyle(fontSize: 14)),
                  ),
                if (onEdit != null)
                  ListTile(
                    onTap: () {
                      Get.back();
                      onEdit!();
                    },
                    minLeadingWidth: 0,
                    leading: const Icon(Icons.edit_note, size: 19),
                    title: const Text('编辑动态', style: TextStyle(fontSize: 14)),
                  ),
                if (onRemove != null)
                  ListTile(
                    onTap: () {
                      Get.back();
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('确定删除该动态?'),
                          actions: [
                            TextButton(
                              onPressed: Get.back,
                              style: overlayStyle(colorScheme.outline),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () {
                                Get.back();
                                onRemove!(item.idStr);
                              },
                              child: const Text('确定'),
                            ),
                          ],
                        ),
                      );
                    },
                    minLeadingWidth: 0,
                    leading: Icon(
                      Icons.delete_outline,
                      color: colorScheme.error,
                      size: 19,
                    ),
                    title: Text(
                      '删除',
                      style: TextStyle(
                        fontSize: 14,
                        color: colorScheme.error,
                      ),
                    ),
                  ),
              ],
              if (!Accounts.main.isLogin)
                ListTile(
                  title: Text(
                    '屏蔽',
                    style: TextStyle(fontSize: 14, color: colorScheme.error),
                  ),
                  leading: Icon(
                    Icons.error_outline_outlined,
                    size: 19,
                    color: colorScheme.error,
                  ),
                  onTap: () {
                    Get.back();
                    Pref.setBlackMid(moduleAuthor.mid!);
                    SmartDialog.showToast('屏蔽成功');
                  },
                  minLeadingWidth: 0,
                )
              else
                ListTile(
                  title: Text(
                    '举报',
                    style: TextStyle(fontSize: 14, color: colorScheme.error),
                  ),
                  leading: Icon(
                    Icons.error_outline_outlined,
                    size: 19,
                    color: colorScheme.error,
                  ),
                  onTap: () {
                    Get.back();
                    autoWrapReportDialog(
                      context,
                      mid: () => moduleAuthor.mid!,
                      ReportOptions.dynamicReport,
                      (reasonType, reasonDesc, banUid) {
                        if (banUid) {
                          VideoHttp.relationMod(
                            mid: moduleAuthor.mid!,
                            act: 5,
                            reSrc: 11,
                          );
                        }
                        return UserHttp.dynamicReport(
                          mid: moduleAuthor.mid!,
                          dynId: item.idStr,
                          reasonType: reasonType,
                          reasonDesc: reasonDesc,
                        );
                      },
                    );
                  },
                  minLeadingWidth: 0,
                ),
              const Divider(thickness: 0.1, height: 1),
              ListTile(
                dense: true,
                onTap: Get.back,
                minLeadingWidth: 0,
                title: Text(
                  '取消',
                  style: TextStyle(color: colorScheme.outline),
                  textAlign: .center,
                ),
              ),
            ],
          ),
        );
        return ModalBottomSheetLayout.width(child: child);
      },
    );
  }
}
