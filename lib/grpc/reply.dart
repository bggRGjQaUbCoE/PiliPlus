import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliPlus/grpc/bilibili/pagination.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/grpc/url.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:fixnum/fixnum.dart';

abstract final class ReplyGrpc {
  static bool antiGoodsReply = Pref.antiGoodsReply;
  static var blockAtOnlyReply = Pref.blockAtOnlyReply;
  static var blockReplyAtCount = Pref.blockReplyAtCount;
  static RegExp replyRegExp = RegExp(
    Pref.banWordForReply,
    caseSensitive: false,
  );
  static bool enableFilter = replyRegExp.pattern.isNotEmpty;

  // static Future replyInfo({required int rpid}) {
  //   return _request(
  //     GrpcUrl.replyInfo,
  //     ReplyInfoReq(rpid: Int64(rpid)),
  //     ReplyInfoReply.fromBuffer,
  //     onSuccess: (response) => response.reply,
  //   );
  // }

  static bool _hasGoods(Url url) =>
      url.hasExtra() &&
      (url.extra.goodsCmControl == Int64.ONE ||
          url.extra.hasGoodsItemId() ||
          url.extra.hasGoodsPrefetchedCache());

  // ref BiliRoamingX
  @pragma('vm:prefer-inline')
  static bool _needRemoveGoodGrpc(ReplyInfo reply) {
    return (reply.content.urls.isNotEmpty &&
            reply.content.urls.values.any(_hasGoods)) ||
        reply.content.message.contains(Constants.goodsUrlPrefix);
  }

  static bool _blockAtOnlyReply(ReplyInfo reply) {
    if (!blockAtOnlyReply) return false;

    final content = reply.content;
    final atNameToMid = content.atNameToMid;
    if (atNameToMid.isEmpty) return false;
    if (content.emotes.isNotEmpty || content.pictures.isNotEmpty) return false;

    final message = content.message;
    final length = message.length;

    int i = 0;

    if (reply.root != reply.parent) {
      i = message.indexOf(':') + 1;
      if (i <= 0) return false;
    }

    var hasAt = false;
    while (i < length) {
      var c = message.codeUnitAt(i);

      if (c case 0x20 /* ` ` */ || 0x0A /* `\n` */ ) {
        i++;
        continue;
      }

      if (c != 0x40 /* `@` */ ) return false;

      i++;
      final nameStart = i;

      while (i < length) {
        c = message.codeUnitAt(i);
        if (c case 0x20 || 0x40 || 0x0A) {
          break;
        }
        i++;
      }

      if (i == nameStart) return false;
      final name = message.substring(nameStart, i);
      if (!atNameToMid.containsKey(name)) return false;

      hasAt = true;
    }

    return hasAt;
  }

  static bool _blockReplyAtCount(ReplyInfo reply) {
    return blockReplyAtCount != null &&
        reply.content.atNameToMid.length >= blockReplyAtCount!;
  }

  static bool needRemoveGrpc(ReplyInfo reply) {
    return GlobalData().blackMids.contains(reply.mid.toInt()) ||
        _blockReplyAtCount(reply) ||
        _blockAtOnlyReply(reply) ||
        (antiGoodsReply && _needRemoveGoodGrpc(reply)) ||
        (enableFilter && replyRegExp.hasMatch(reply.content.message));
  }

  /// 关键词过滤把一整页全滤掉时，最多再追加拉这么多页。
  ///
  /// 旧实现是 `return mainList(... offset: nextOffset)` 的尾递归：过滤配置越狠，
  /// 递归越深（页数无上限，栈深与首屏延迟都不可控）。改成迭代 + 硬上限；达到上限
  /// 就返回当前页的结果——offset 仍在 `paginationReply.nextOffset` 里，加载更多可续。
  static const int maxFilteredMainListPages = 5;

  static Future<LoadingState<MainListReply>> mainList({
    required int type,
    required int oid,
    Int64? rpid,
    required Mode mode,
    required String? offset,
    // Int64? cursorNext,
  }) {
    return loadMainListFilteredPages(
      offset: offset,
      fetchPage: (pageOffset) => GrpcReq.request(
        GrpcUrl.mainList,
        MainListReq(
          oid: Int64(oid),
          type: Int64(type),
          rpid: rpid,
          // cursor: CursorReq(
          //   mode: mode,
          //   next: cursorNext,
          // ),
          mode: mode,
          pagination: pageOffset == null
              ? null
              : FeedPagination(offset: pageOffset),
        ),
        MainListReply.fromBuffer,
      ),
    );
  }

  /// 楼中楼主列表的关键词过滤（UP 置顶 + 一级/二级回复）。
  static void _filterMainListPage(MainListReply response) {
    if (response.hasUpTop()) {
      final topReply = response.upTop;
      if (needRemoveGrpc(topReply)) {
        response.clearUpTop();
      } else {
        topReply.replies.removeWhere(needRemoveGrpc);
      }
    }

    if (response.replies.isNotEmpty) {
      response.replies.removeWhere((item) {
        final hasMatch = needRemoveGrpc(item);
        if (!hasMatch && item.replies.isNotEmpty) {
          item.replies.removeWhere(needRemoveGrpc);
        }
        return hasMatch;
      });
    }
  }

  /// 迭代拉页并过滤，直到「有可见内容」或触达 [maxFilteredMainListPages]。
  ///
  /// `fetchPage` 是唯一 I/O 缝，供单测注入假页；生产调用见 [mainList]。
  @visibleForTesting
  static Future<LoadingState<MainListReply>> loadMainListFilteredPages({
    required Future<LoadingState<MainListReply>> Function(String? offset)
    fetchPage,
    required String? offset,
  }) async {
    var currentOffset = offset;
    var pages = 0;
    while (true) {
      pages++;
      final res = await fetchPage(currentOffset);
      if (res case Success(:final response)) {
        _filterMainListPage(response);
        final nextOffset = response.paginationReply.nextOffset;
        if (response.replies.isEmpty &&
            !response.hasUpTop() &&
            nextOffset.isNotEmpty &&
            !response.cursor.isEnd &&
            pages < maxFilteredMainListPages) {
          currentOffset = nextOffset;
          continue;
        }
      }
      return res;
    }
  }

  static Future<LoadingState<DetailListReply>> detailList({
    required int type,
    required int oid,
    required int root,
    required int rpid,
    required Mode mode,
    required String? offset,
    Map<Int64, ReplyInfo>? removed,
  }) async {
    final res = await GrpcReq.request(
      GrpcUrl.detailList,
      DetailListReq(
        oid: Int64(oid),
        type: Int64(type),
        root: Int64(root),
        rpid: Int64(rpid),
        scene: DetailListScene.REPLY,
        mode: mode,
        pagination: offset == null ? null : FeedPagination(offset: offset),
      ),
      DetailListReply.fromBuffer,
    );
    return res
      ..dataOrNull?.root.replies.removeWhere(
        removed == null
            ? needRemoveGrpc
            : (i) {
                final flag = needRemoveGrpc(i);
                if (flag) removed[i.id] = i;
                return flag;
              },
      );
  }

  static Future<LoadingState<FoldListResp>> foldList({
    required int type,
    required int oid,
    required FeedPagination pagination,
  }) async {
    final res = await GrpcReq.request(
      GrpcUrl.foldList,
      FoldListReq(
        oid: Int64(oid),
        type: Int64(type),
        pagination: pagination,
      ),
      FoldListResp.fromBuffer,
    );
    return res..dataOrNull?.replies.removeWhere(needRemoveGrpc);
  }

  static Future<LoadingState<DialogListReply>> dialogList({
    required int type,
    required int oid,
    required int root,
    required int dialog,
    required String? offset,
  }) async {
    final res = await GrpcReq.request(
      GrpcUrl.dialogList,
      DialogListReq(
        oid: Int64(oid),
        type: Int64(type),
        root: Int64(root),
        dialog: Int64(dialog),
        pagination: offset == null ? null : FeedPagination(offset: offset),
      ),
      DialogListReply.fromBuffer,
    );
    return res..dataOrNull?.replies.removeWhere(needRemoveGrpc);
  }

  static Future<LoadingState<SearchItemReply>> searchItem({
    required int page,
    required SearchItemType itemType,
    required int oid,
    required int type,
    String? keyword,
  }) {
    return GrpcReq.request(
      GrpcUrl.searchItem,
      SearchItemReq(
        cursor: SearchItemCursorReq(
          next: Int64(page),
          itemType: itemType,
        ),
        oid: Int64(oid),
        type: Int64(type),
        keyword: keyword,
      ),
      SearchItemReply.fromBuffer,
    );
  }

  static Future<LoadingState<TranslateReplyResp>> translateReply({
    required Int64 type,
    required Int64 oid,
    required Int64 rpid,
  }) {
    return GrpcReq.request(
      GrpcUrl.translateReply,
      TranslateReplyReq(
        type: type,
        oid: oid,
        rpids: [rpid],
      ),
      TranslateReplyResp.fromBuffer,
    );
  }
}
