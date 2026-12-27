import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

abstract final class ReplyUtils {
  static void onCheckReply({
    required ReplyInfo replyInfo,
    required bool biliSendCommAntifraud,
    required sourceId,
    required bool isManual,
  }) {
    try {
      _checkReply(
        oid: replyInfo.oid.toInt(),
        type: replyInfo.type.toInt(),
        id: replyInfo.id.toInt(),
        message: replyInfo.content.message,
        //
        root: replyInfo.root.toInt(),
        parent: replyInfo.parent.toInt(),
        ctime: replyInfo.ctime.toInt(),
        pictures: replyInfo.content.pictures
            .map((item) => item.toProto3Json())
            .toList(),
        mid: replyInfo.mid.toInt(),
        //
        isManual: isManual,
        biliSendCommAntifraud: biliSendCommAntifraud,
        sourceId: sourceId,
      );
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }

  // ref https://github.com/freedom-introvert/biliSendCommAntifraud
  static Future<void> _checkReply({
    required int oid,
    required int type,
    required int id,
    required String message,
    required int root,
    required int parent,
    required int ctime,
    required List pictures,
    required int mid,
    bool isManual = false,
    required bool biliSendCommAntifraud,
    required sourceId,
  }) async {
    // biliSendCommAntifraud
    if (Platform.isAndroid && biliSendCommAntifraud) {
      try {
        final cookieString = Accounts.main.cookieJar
            .toJson()
            .entries
            .map((i) => '${i.key}=${i.value}')
            .join(';');
        PiliAndroidHelper.biliSendCommAntifraud(
          0,
          oid,
          type,
          id,
          root,
          parent,
          ctime,
          message,
          pictures,
          sourceId,
          mid,
          cookieString,
        );
      } catch (e) {
        if (kDebugMode) debugPrint('biliSendCommAntifraud: $e');
      }
      return;
    }

    // CommAntifraud
    if (!isManual) {
      await Future.pause(const Duration(seconds: 8));
    }
    void showReplyCheckResult(String message, {bool isBan = false}) {
      showDialog(
        context: Get.context!,
        barrierDismissible: isManual,
        builder: (context) {
          final colorScheme = ColorScheme.of(context);
          final color = isBan ? colorScheme.error : colorScheme.primary;
          final actions = [
            if (isBan)
              TextButton(
                onPressed: () {
                  Get.back();
                  String? uri;
                  switch (type) {
                    case 1:
                      uri = IdUtils.av2bv(oid);
                    case 17:
                      uri = 'https://www.bilibili.com/opus/$oid';
                  }
                  if (uri != null) {
                    Utils.copyText(uri);
                  }
                  Get.toNamed(
                    '/webview',
                    parameters: {
                      'url':
                          'https://www.bilibili.com/h5/comment/appeal?${ThemeUtils.themeUrl(colorScheme.isDark)}',
                    },
                  );
                },
                child: const Text('申诉'),
              ),
            if (!isManual)
              TextButton(
                onPressed: Get.back,
                child: Text(
                  '关闭',
                  style: TextStyle(color: colorScheme.outline),
                ),
              ),
          ];
          return AlertDialog(
            title: Text.rich(
              TextSpan(
                children: [
                  WidgetSpan(
                    alignment: .middle,
                    child: isBan
                        ? Icon(
                            size: 22,
                            color: color,
                            Icons.highlight_off_outlined,
                          )
                        : Icon(
                            size: 22,
                            color: color,
                            Icons.check_circle_outline_rounded,
                          ),
                  ),
                  TextSpan(
                    text: ' 评论检查结果',
                    style: TextStyle(color: color),
                  ),
                ],
              ),
            ),
            content: SelectionText(message),
            actions: actions.isEmpty ? null : actions,
          );
        },
      );
    }

    // root reply
    if (root == 0) {
      // no cookie check
      final res = await ReplyHttp.replyList(
        isLogin: false,
        oid: oid,
        nextOffset: '',
        type: type,
        sort: ReplySortType.time.index,
        page: 1,
      );

      if (res case Error(:final errMsg)) {
        SmartDialog.showToast('获取评论主列表时发生错误：$errMsg');
        return;
      } else if (res case Success(:final response)) {
        final index =
            response.replies?.indexWhere((item) => item.rpid == id) ?? -1;
        if (index != -1) {
          // found
          showReplyCheckResult('无账号状态下找到了你的评论，评论正常！\n\n你的评论：$message');
        } else {
          // not found

          // cookie check
          final res1 = await ReplyHttp.replyReplyList(
            isLogin: true,
            oid: oid,
            root: id,
            pageNum: 1,
            type: type,
          );

          if (res1 is Error) {
            // not found
            showReplyCheckResult('无法找到你的评论。\n\n你的评论：$message', isBan: true);
          } else {
            // found

            // no cookie check
            final res2 = await ReplyHttp.replyReplyList(
              isLogin: false,
              oid: oid,
              root: id,
              pageNum: 1,
              type: type,
              isCheck: true,
            );

            if (res2 is Error) {
              // not found
              showReplyCheckResult(
                res2.errMsg?.startsWith('12022') == true
                    ? '你的评论被shadow ban（仅自己可见）！\n\n你的评论: $message'
                    : '评论不可见(${res2.errMsg}): $message',
                isBan: true,
              );
            } else {
              // found
              showReplyCheckResult(
                isManual
                    ? '无账号状态下找到了你的评论，评论正常！\n\n你的评论：$message'
                    : '''
你评论状态有点可疑，虽然无账号翻找评论区获取不到你的评论，但是无账号可通过
https://api.bilibili.com/x/v2/reply/reply?oid=$oid&pn=1&ps=20&root=$id&type=$type
获取你的评论，疑似评论区被戒严或者这是你的视频。

你的评论：$message''',
              );
            }
          }
        }
      }
    } else {
      for (int i = 1; ; i++) {
        final res3 = await ReplyHttp.replyReplyList(
          isLogin: false,
          oid: oid,
          root: root,
          pageNum: i,
          type: type,
          isCheck: true,
        );
        if (res3 is Error) {
          break;
        } else {
          final data = res3.data;
          if (data.replies.isNullOrEmpty) {
            break;
          }
          int index = data.replies!.indexWhere((item) => item.rpid == id);
          if (index == -1) {
            // not found
          } else {
            // found
            showReplyCheckResult('无账号状态下找到了你的评论，评论正常！\n\n你的评论：$message');
            return;
          }
        }
      }

      for (int i = 1; ; i++) {
        final res4 = await ReplyHttp.replyReplyList(
          isLogin: true,
          oid: oid,
          root: root,
          pageNum: i,
          type: type,
          isCheck: true,
        );
        if (res4 is Error) {
          break;
        } else {
          final data = res4.data;
          if (data.replies.isNullOrEmpty) {
            break;
          }
          int index = data.replies!.indexWhere((item) => item.rpid == id);
          if (index == -1) {
            // not found
          } else {
            // found
            showReplyCheckResult(
              '你的评论被shadow ban（仅自己可见）！\n\n你的评论: $message',
              isBan: true,
            );
            return;
          }
        }
      }

      showReplyCheckResult('评论不可见: $message', isBan: true);
    }
  }

  static ReplyInfo replyCast(Map res) {
    Map? emote = res['content']['emote'];
    if (emote != null) {
      emote.forEach((key, value) {
        value['size'] = value['meta']['size'];
      });
      res['content']['emotes'] = emote;
    }
    final member = res['member'];
    final vip = member['vip'];
    final pendant = member['pendant'];
    final userSailingV2 = member['user_sailing_v2'];
    final cardBg = userSailingV2?['card_bg'];
    final fan = cardBg?['fan'];
    final fansDetail = member['fans_detail'];

    final memberV2 = {
      'basic': {
        'mid': member['mid'],
        'name': member['uname'],
        'face': member['avatar'],
        'level': member['level_info']['current_level'],
      },
      'vip': {
        'type': vip['vipType'],
        'status': vip['vipStatus'],
      },
      'official': {
        'verifyType': member['official_verify']['type'],
      },
      'senior': {
        'isSeniorMember': member['is_senior_member'],
      },
      'garb': {
        'pendantImage': pendant['image'],
        'cardImage': cardBg?['image'],
        'cardNumber': fan?['num_desc'],
        'cardFanColor': fan?['color'],
        'fanNumPrefix': fan?['num_prefix'],
      },
      if (fansDetail != null)
        'medal': {
          'name': fansDetail['medal_name'],
          'level': fansDetail['level'],
          'colorName': fansDetail['medal_color_name'],
          'colorStart': fansDetail['medal_color'],
        },
    };
    return ReplyInfo.create()..mergeFromProto3Json(
      res
        ..['content'].remove('members')
        ..['id'] = res['rpid']
        ..['memberV2'] = memberV2,
      ignoreUnknownFields: true,
    );
  }
}
