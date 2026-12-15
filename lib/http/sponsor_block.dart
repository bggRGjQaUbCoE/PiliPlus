import 'dart:convert';
import 'dart:isolate';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/flash_drop_protocol.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

/// Native implementation of https://github.com/HSSkyBoy/BiliFlashDrop
/// Keep all user-selected servers isolated from the Bilibili cookie jar.
abstract final class SponsorBlock {
  static final _client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
      sendTimeout: const Duration(seconds: 5),
      followRedirects: false,
      validateStatus: (_) => true,
      headers: {'x-ext-version': BuildConfig.versionName},
    ),
  );

  static Future<Response> _request(
    String url, {
    String method = 'GET',
    Map<String, dynamic>? queryParameters,
    Object? data,
  }) async {
    try {
      return await _client.request(
        url,
        queryParameters: queryParameters,
        data: data,
        options: Options(method: method),
      );
    } on DioException catch (e) {
      return Response(requestOptions: e.requestOptions, statusCode: -1);
    } on FormatException {
      return Response(
        requestOptions: RequestOptions(path: url),
        statusCode: -1,
      );
    }
  }

  static Error getErrMsg(Response res) {
    String statusMessage = switch (res.statusCode) {
      200 => '意料之外的响应',
      400 => '参数错误',
      403 => '被自动审核机制拒绝',
      404 => '未找到数据',
      409 => '重复提交',
      429 => '提交太快（触发速率控制）',
      500 => '服务器无法获取信息',
      -1 => '无法连接空降助手服务器',
      _ => res.statusMessage ?? res.statusCode.toString(),
    };
    if (res.statusCode != null && res.statusCode != -1) {
      final data = res.data;
      if (data is String && data.isNotEmpty && data.length < 200) {
        statusMessage = '$statusMessage：$data';
      }
    }
    return Error(statusMessage, code: res.statusCode);
  }

  static String _api(String url) => '${Pref.blockServer}/api/$url';

  static Future<LoadingState<List<SegmentItemModel>>> getSkipSegments({
    required String bvid,
    required int cid,
  }) async {
    final res = await _request(
      _api('${SponsorBlockApi.skipSegments}/${FlashDropProtocol.prefix(bvid)}'),
    );
    if (res.statusCode != 200 || res.data is! List) return getErrMsg(res);
    final items =
        FlashDropProtocol.segments(
            res.data as List,
            bvid,
            cid,
          ).map(_parseSegment).nonNulls.toList()
          ..sort((a, b) => a.segment.first.compareTo(b.segment.first));
    return Success(items);
  }

  static SegmentItemModel? _parseSegment(Map<String, dynamic> row) {
    if (row['segment'] case [num start, num end]) {
      if (!start.isFinite || !end.isFinite || start < 0 || end < start) {
        return null;
      }
      try {
        return SegmentItemModel.fromJson(row);
      } on TypeError {
        // One malformed contribution must not discard other valid segments.
      } on UnsupportedError {
        // A timestamp outside the representable range.
      }
    }
    return null;
  }

  static Future<LoadingState<void>> voteOnSponsorTime({
    required String uuid,
    int? type,
    SegmentType? category,
  }) async {
    assert((type == null) != (category == null));
    final res = await _request(
      _api(SponsorBlockApi.voteOnSponsorTime),
      queryParameters: {
        'UUID': uuid,
        'type': ?type,
        'category': ?category?.name,
        'userID': Pref.blockUserID,
      },
      method: 'POST',
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> viewedVideoSponsorTime(String uuid) async {
    final res = await _request(
      _api(SponsorBlockApi.viewedVideoSponsorTime),
      queryParameters: {'UUID': uuid},
      method: 'POST',
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<UserInfo>> userInfo(
    List<String> query, {
    String? userId,
  }) async {
    final url = _api(SponsorBlockApi.userInfo);
    final id = userId ?? Pref.blockUserID;
    final res = await _request(
      url,
      queryParameters: {
        'publicUserID': await Isolate.run(() => FlashDropProtocol.publicId(id)),
        'values': jsonEncode(query),
      },
    );
    if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
      try {
        return Success(UserInfo.fromJson(res.data));
      } on TypeError {
        return const Error('用户统计格式错误');
      }
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<List<SegmentItemModel>>> postSkipSegments({
    required String bvid,
    required int cid,
    required double videoDuration,
    required List<PostSegmentModel> segments,
  }) async {
    final res = await _request(
      _api(SponsorBlockApi.skipSegments),
      data: {
        'videoID': bvid,
        'cid': cid.toString(),
        'userID': Pref.blockUserID,
        'userAgent': kDebugMode
            ? Constants.userAgent
            : '${Constants.appName}/${BuildConfig.versionName}',
        'videoDuration': videoDuration,
        'segments': segments
            .map(
              (item) => {
                'segment': [item.segment.first, item.segment.second],
                'category': item.category.name,
                'actionType': item.actionType.name,
              },
            )
            .toList(),
      },
      method: 'POST',
    );

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        final posted = <SegmentItemModel>[];
        for (
          var index = 0;
          index < list.length && index < segments.length;
          index++
        ) {
          final row = list[index];
          if (row is! Map<String, dynamic>) continue;
          final source = segments[index];
          // Some servers acknowledge contributions with only a UUID.
          final item = _parseSegment({
            'cid': cid.toString(),
            'videoDuration': videoDuration,
            'segment': [source.segment.first, source.segment.second],
            'category': source.category.name,
            'actionType': source.actionType.name,
            ...row,
          });
          if (item != null) posted.add(item);
        }
        return Success(posted);
      }
    }
    return getErrMsg(res);
  }

  /// {
  ///   "bvID": string,     // B站视频BVID
  ///   "cid": string,      // 视频CID
  ///   "ytbID": string,    // YouTube视频ID
  ///   "UUID": string,     // 绑定记录的UUID（不是视频中片段的UUID，是绑定记录本身的UUID）
  ///   "votes": int,       // 绑定记录的投票数
  ///   "locked": int,      // 绑定记录是否锁定
  /// }
  /// TODO: show port video info dialog
  static Future<LoadingState<String>> getPortVideo({
    required String bvid,
    required int cid,
  }) async {
    final res = await _request(
      _api('${SponsorBlockApi.portVideo}/${FlashDropProtocol.prefix(bvid)}'),
    );
    if (res.statusCode == 200 && res.data is List) {
      for (final row in res.data as List) {
        if (row is Map &&
            row['bvID'] == bvid &&
            row['cid'].toString() == cid.toString()) {
          if (row['ytbID'] case String id) return Success(id);
        }
      }
      return const Error('未找到绑定记录', code: 404);
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<String>> postPortVideo({
    required String bvid,
    required int cid,
    required String ytbId,
    required int videoDuration,
  }) async {
    final res = await _request(
      _api(SponsorBlockApi.portVideo),
      data: {
        'bvID': bvid,
        'cid': cid.toString(),
        'ytbID': ytbId,
        'userID': Pref.blockUserID,
        'biliDuration': videoDuration,
        'userAgent': '${Constants.appName}/${BuildConfig.versionName}',
      },
      method: 'POST',
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['UUID'] case String uuid) {
          return Success(uuid);
        }
      }
    }
    return getErrMsg(res);
  }
}
